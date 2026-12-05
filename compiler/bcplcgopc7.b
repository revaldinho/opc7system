SECTION "bcplcgopc7"

// bcplcgopc7.b - OCODE to OPC7 assembler code generator, for the OPC7 system's pipelined CPU
// (opc7hpcpu.v). Started 12/11/2026 in the OPC repository; moved to opc7system 02/12/2026.
//
// Translates the OCODE of Martin Richards' BCPL front end (com/bcplsyn.b, com/bcpltrn.b) to
// assembler for opc7asm.py. It follows the structure of the ARMv7 code generator
// com/bcplcgarmv7.b (D. J. Allerton, adapted by M. Richards): a simulated stack (SS) of
// OCODE operands held as constants, variables, addresses or registers, and register
// slaving, which remembers which registers hold which variables and constants within a basic
// block. The ARM instruction encoding, literal pools, static relocation and object file
// output are replaced by assembler text: opc7asm.py resolves the labels. opc7sched.py then
// reorders each basic block for the pipeline, and sial2opc.py -a links the result with the
// OPC7 syslib (opc/bcpl/opc7_syslib.s), which has this convention's sys() (__sys_regargs) and
// helpers (__mul4, __div4, __mod4; byte access is inline). Code from the SIAL route can't be mixed
// with it: bcpllib is compiled by this back end too (compiler/Makefile).
//
// The calling convention:
//   r1-r3     arguments 1-3; arguments 4 onwards in the new frame; r1 the result
//   r4        the function's address, on a call through a register or global
//   r11 = P   the frame pointer: P!0 old P, P!1 return address, P!2 unused (the SIAL route's
//             entry address), P!3 onwards arguments 1 onwards (1-3 stored there by the
//             function itself, unless kept in registers). The caller sets P!K := P and
//             P := P+K, then jsr r13
//   r12 = G   the global vector
//   r13       link. A function that calls nothing (a leaf, found by the look-ahead) keeps its
//             return address in r13; the others store it at P!1
//   r5-r8     register variables: up to four locals the look-ahead chooses, kept across calls
//             (a function saves those it uses in its frame and restores them)
//   r0 = 0, r9, r10, r14 (the syslib's) and r15 = pc are not used by compiled code
// r1-r4 hold SS items and slaved values and are not preserved by calls.
// The front end must be run with NOSELST (no SELLD or SELST): selectors become shifts and
// masks. No floating point.

GET "libhdr"
GET "bcplfecg"

MANIFEST
{
  r0 = 0; r1 = 1; r2 = 2; r3 = 3; r4 = 4; r5 = 5; r6 = 6; r7 = 7; r8 = 8
  rp = 11       // P
  rg = 12       // G
  rl = 13       // link
  pc = 15
  rlo = 1       // registers for SS items and slaving: r1-r4
  rhi = 4
  rvlo = 5      // register variables: r5-r8, kept across calls
  nvregs = 4
  maxdepth = 16 // function nesting with per-function state (fstate)
  maxloops = 200

  // Class bits: bits 1-4 are the registers r1-r4
  c_regs = #x001E
  c_r    = #x0400    // the item is a register
  c_cr   = #x0800    // its value is in a register (it is one or one is slaved to it)
  c_m    = #x1000    // alterable memory
  c_w    = #x2000    // a constant

  // SS item kinds
  k_loc    = #01
  k_glob   = #02
  k_lab    = #03
  k_lv     = #20
  k_lvloc  = k_loc + k_lv
  k_lvglob = k_glob + k_lv
  k_lvlab  = k_lab + k_lv
  k_fnlab  = #30
  k_numb   = #40
  k_reg    = #50

  // Conditions: the four that OPC7 tests after cmp or scmp, and two more
  b_EQ = 0; b_NE = 1; b_LS = 2; b_GE = 3; b_GR = 4; b_LE = 5
  // registers the syslib helpers change (r13 aside)
  m_div = #x1E      // __div4, __mod4: r1-r4
  m_mul = #x1E      // __mul4: r1-r4
  m_gbyt = #x1A     // __gbyt4: r1, r3, r4
  m_pbyt = #x1E     // __pbyt4: r1-r4
  lf_def = 1          // labflag bits: LAB seen by scanllp
  lf_back = 2         //   a reference after the LAB, or the label used as a value
  lf_jumped = 4       //   a forward jump seen: labstate holds the merged state
  b_CS = 6            // carry set: unsigned >= after cmp
  b_BR = 14
  b_NONE = 99

  gn_stop = 2
  blkupb = 3
}

GLOBAL
{
  cgsects : cgg
  rdl; rdgn; newlab; checklab; cgerror
  initstack; stack; store; scan; cgpendingop
  cgdyadic; cgmonadic; cgshift; cghelper; helperlink; pow2; cgmulk; cgdivp2; cgrelop; cgcmp
  movetoanyr; movetor; nextfree; choosereg; resultreg; opreg; isvar; vregof; fslot; setstate; storevar
  forgetall; forgetset; forgetvar; forgetallvars; forgetr; initslave; remem; moveinfo
  regsinuse; regswithinfo; regscontaining; isinslave; regusedby; isfree; freereg
  storet; loadt; lose1; swapargs
  cgstind; storein; cgrv; cgbyteap
  cgglobal; cgentry; cgsave; scanfn; scanpass; scanref; mergejump; atlabel; inlist; argreg; argitem; argtoreg; cgapply; cgreturn; cgjump; cgswitch; swtable; swchop; swcmp
  setlab; cgstring; cgdata; class
  getblk; freeblk
  genbranch; jmpfn; compjfn
  emit; wrlab; wrpred; ldconst; fits16
  dboutput; wrkn

  // Variables
  arg1; arg2; ssp; tempt; tempv
  dp; freelist; incode; labv
  maxgn; maxlab; maxssp
  op; labnumber; pendingop; procdepth
  dlist; dliste       // static data: (next, label, value) blocks
  slave
  sectname            // the SECTION name, for label prefixes
  ninstr              // instructions written
  minllp              // the lowest local whose address the function takes (scanllp)
  labflag; labstate   // per label flags and register states (see mergejump)
  fstate              // per nesting depth: argend, shift, minllp, the variables' slots
  fnargend            // the current function: slots below this (P!0 to the arguments) are
  fnshift             //   as OCODE has them, the rest move up by fnshift (the save area)
  vslotv              //   vslotv!i: the slot kept in register r5+i, or 0
  outerscan           // the look-ahead is for an outermost function (sets labflag)
  scanlevel           // the look-ahead saw global 15 (level) used
  scancall            // the look-ahead saw a call in the function itself (or stopped early)
  fnleaf              // the current function makes no calls: r13 stays in r13 (02/12/2026)
  wsfloor             // the end of the fixed workspace, for getblk
  savedout
}

LET cgdebughelp() BE
{ writef("Values of debug for the BCPL to OPC7 codegenerator*n")
  writef("11 Comment each OCODE operator in the output*n")
  writef("13 ... and show the simulated stack*n")
  writef("14 ... and show the register contents*n")
}

LET codegenerate(workspace, workspacesize) BE
{ LET sv = VEC 16
  IF workspacesize<2000 DO
  { cgerror("Too little workspace")
    errcount := errcount+1
    longjump(fin_p, fin_l)
  }
  sectname := sv
  sectname%0 := 0
  ninstr := 0
  savedout := output()
  selectoutput(tostream)
  writef("## OPC7 assembler from bcplcgopc7.b*n")
  writef("## REGARGS*n")        // this calling convention: sial2opc.py -a uses __sys_regargs
  op := rdn()
  cgsects(workspace, workspacesize)
  selectoutput(savedout)
  writef("Code size = %n instructions*n", ninstr)
}

AND cgsects(workvec, vecsize) BE UNTIL op=0 DO
{ LET p = workvec
  tempv := p
  p := p+90
  tempt := p
  labv := p
  dp := workvec+vecsize
  labnumber := (dp-p)/30+10
  p := p+labnumber
  FOR lp = labv TO p-1 DO !lp := -1
  labflag := p                        // per label: lf_def, lf_back, lf_jumped (scanllp, mergejump)
  labstate := p+labnumber             // per label: the registers' contents at its jumps so far
  p := p+2*labnumber
  FOR lp = labflag TO p-1 DO !lp := 0
  FOR lp = p+16 TO p+16+maxdepth*8-1 DO !lp := 0
  slave := p
  p := p+16
  fstate := p
  p := p+maxdepth*8
  wsfloor := p
  setstate(0)
  incode := FALSE
  minllp := 0
  maxgn, maxlab, maxssp, procdepth := 0, 0, 0, 0
  dlist, dliste, freelist := 0, @dlist, 0
  initstack(3)
  initslave()

  IF op=s_section DO
  { LET n = rdn()
    FOR i = 1 TO n DO
    { LET c = rdn()
      IF i<=60 DO sectname%i := c
    }
    sectname%0 := n<=60 -> n, 60
    writef("## SECTION %s*n", sectname)
    op := rdn()
  }
  scan()
  op := rdn()
}

// ------------------------------------------------------------------
// Assembler output
// ------------------------------------------------------------------

// Write one instruction: the format f with up to five arguments; %L in the arguments'
// place is not available in writef, so labels are written with wrlab by the callers that
// need them.
AND emit(f, a, b, c, d, e) BE
{ writes("        ")
  writef(f, a, b, c, d, e)
  newline()
  ninstr := ninstr+1
}

AND wrlab(l) BE writef("%s_L%n", sectname, l)

AND wrpred(c) BE writes(c=b_EQ -> "z.",
                        c=b_NE -> "nz.",
                        c=b_LS -> "mi.",
                        c=b_GE -> "pl.",
                        c=b_CS -> "c.", "")

AND fits16(n) = -32768 <= n <= 32767

// r := n
AND ldconst(r, n) BE
{ TEST fits16(n)
  THEN emit("mov r%n,r0,%n", r, n)
  ELSE TEST -#x80000 <= n <= #x7FFFF
       THEN emit("lmov r%n,%n", r, n)
       ELSE { // the low half (sign extended, then replaced at the top by movt), then the top
              LET lo, hi = n & #xFFFF, n>>16 & #xFFFF
              IF lo>=#x8000 DO lo := lo-#x10000
              IF hi>=#x8000 DO hi := hi-#x10000
              emit("mov r%n,r0,%n", r, lo)
              emit("movt r%n,r0,%n", r, hi)
            }
}

// ------------------------------------------------------------------
// OCODE reading and labels
// ------------------------------------------------------------------

AND rdl() = VALOF
{ LET l = rdn()
  IF maxlab<l DO
  { maxlab := l
    checklab()
  }
  RESULTIS l
}

AND rdgn() = VALOF
{ LET g = rdn()
  IF maxgn<g DO maxgn := g
  RESULTIS g
}

AND newlab() = VALOF
{ labnumber := labnumber-1
  checklab()
  RESULTIS labnumber
}

AND checklab() BE IF maxlab>=labnumber DO
{ cgerror("Too many labels - increase workspace")
  errcount := errcount+1
  longjump(fin_p, fin_l)
}

AND cgerror(mes, a) BE
{ LET o = output()
  selectoutput(savedout)
  writes("*n CG Error: ")
  writef(mes, a)
  newline()
  selectoutput(o)
  errcount := errcount+1
  IF errcount>errmax DO
  { writes("Too many errors*n")
    longjump(fin_p, fin_l)
  }
}

// ------------------------------------------------------------------
// The simulated stack (as in bcplcgarmv7.b)
// ------------------------------------------------------------------

AND initstack(n) BE
{ arg2, arg1, ssp := tempv, tempv+3, n
  pendingop := s_none
  h1!arg2, h2!arg2, h3!arg2 := k_loc, ssp-2, ssp-2
  h1!arg1, h2!arg1, h3!arg1 := k_loc, ssp-1, ssp-1
  IF maxssp<ssp DO maxssp := ssp
}

AND stack(n) BE
{ IF maxssp<n DO maxssp := n
  IF n>=ssp+4 DO
  { store(0, ssp-1)
    initstack(n)
    RETURN
  }
  WHILE n>ssp DO loadt(k_loc, ssp)
  UNTIL n=ssp DO
  { IF arg2=tempv DO
    { TEST n=ssp-1
      THEN { ssp := n
             h1!arg1, h2!arg1, h3!arg1 := h1!arg2, h2!arg2, ssp-1
             h1!arg2, h2!arg2, h3!arg2 := k_loc, ssp-2, ssp-2
           }
      ELSE initstack(n)
      RETURN
    }
    arg1, arg2, ssp := arg1-3, arg2-3, ssp-1
  }
}

// Store all SS items from A to B in their true locations on the stack
AND store(a, b) BE
{ FOR p = tempv TO arg1 BY 3 DO
  { LET s = h3!p
    IF s>b BREAK
    IF s>=a & h1!p=k_reg DO storet(p)
  }
  FOR p = tempv TO arg1 BY 3 DO
  { LET s = h3!p
    IF s>b RETURN
    IF s>=a DO storet(p)
  }
}

AND loadt(k, n) BE
{ cgpendingop()
  TEST arg1+3=tempt
  THEN { storet(tempv)  // SS overflow
         FOR t = tempv TO arg2+2 DO t!0 := t!3
       }
  ELSE arg1, arg2 := arg1+3, arg2+3
  h1!arg1, h2!arg1, h3!arg1 := k, n, ssp
  ssp := ssp+1
  IF maxssp<ssp DO maxssp := ssp
}

// Replace the top two SS items by (K,N)
AND lose1(k, n) BE
{ ssp := ssp-1
  TEST arg2=tempv
  THEN { h1!arg2, h2!arg2 := k_loc, ssp-2
         h3!arg2 := ssp-2
       }
  ELSE { arg1 := arg2
         arg2 := arg2-3
       }
  h1!arg1, h2!arg1, h3!arg1 := k, n, ssp-1
}

AND swapargs() BE
{ LET k, n = h1!arg1, h2!arg1
  h1!arg1, h2!arg1 := h1!arg2, h2!arg2
  h1!arg2, h2!arg2 := k, n
}

// ------------------------------------------------------------------
// The OCODE scanner
// ------------------------------------------------------------------

AND scan() BE
{ IF debug>=11 DO
  { writef("## %s", opname(op))
    UNLESS pendingop=s_none DO writef("  (pending %s)", opname(pendingop))
    newline()
    dboutput()
  }

  SWITCHON op INTO
  { DEFAULT:
      cgerror("Bad OCODE op %n", op)
      ENDCASE

    CASE 0:
      RETURN

    CASE s_needs:
    { LET n = rdn()
      FOR i = 1 TO n DO rdn()
      ENDCASE
    }

    CASE s_lp:    loadt(k_loc, rdn());      ENDCASE
    CASE s_lg:    loadt(k_glob, rdgn());    ENDCASE
    CASE s_ll:    loadt(k_lab, rdl());      ENDCASE
    CASE s_lf:    loadt(k_fnlab, rdl());    ENDCASE
    CASE s_ln:    loadt(k_numb, rdn());     ENDCASE
    CASE s_lstr:  cgstring(rdn());          ENDCASE
    CASE s_true:  loadt(k_numb, -1);        ENDCASE
    CASE s_false: loadt(k_numb, 0);         ENDCASE
    CASE s_llp:   loadt(k_lvloc, rdn());    ENDCASE
    CASE s_llg:   loadt(k_lvglob, rdgn());  ENDCASE
    CASE s_lll:   loadt(k_lvlab, rdl());    ENDCASE

    CASE s_sp:    storein(k_loc, rdn());    ENDCASE
    CASE s_sg:    storein(k_glob, rdgn());  ENDCASE
    CASE s_sl:    storein(k_lab, rdl());    ENDCASE

    CASE s_stind: cgstind();                ENDCASE
    CASE s_rv:    cgrv();                   ENDCASE

    CASE s_mul: CASE s_div: CASE s_mod:
    CASE s_add: CASE s_sub:
    CASE s_eq:  CASE s_ne:
    CASE s_ls:  CASE s_gr: CASE s_le: CASE s_ge:
    CASE s_lshift: CASE s_rshift:
    CASE s_logand: CASE s_logor: CASE s_eqv: CASE s_xor:
    CASE s_not: CASE s_neg: CASE s_abs:
      cgpendingop()
      pendingop := op
      ENDCASE

    CASE s_jt:    cgjump(TRUE, rdl());      ENDCASE
    CASE s_jf:    cgjump(FALSE, rdl());     ENDCASE

    CASE s_goto:
      cgpendingop()
      store(0, ssp-2)
      TEST h1!arg1=k_fnlab
      THEN genbranch(b_BR, h2!arg1)
      ELSE { LET r = movetoanyr(arg1)
             IF incode DO emit("mov pc,r%n", r)
           }
      stack(ssp-1)
      incode := FALSE
      ENDCASE

    CASE s_lab:
      cgpendingop()
      store(0, ssp-1)
      { LET l = rdl()
        setlab(l)
        atlabel(l)
      }
      incode := procdepth>0
      ENDCASE

    CASE s_query:
      loadt(k_loc, ssp)
      ENDCASE

    CASE s_stack:
      cgpendingop()
      stack(rdn())
      ENDCASE

    CASE s_store:
      cgpendingop()
      store(0, ssp-1)
      ENDCASE

    CASE s_entry:
    { LET l = rdl()
      LET n = rdn()
      cgentry(l, n)
      procdepth := procdepth+1
      ENDCASE
    }

    CASE s_save:
      cgsave(rdn())
      ENDCASE

    CASE s_fnap:
    CASE s_rtap:
      cgapply(op, rdn())
      ENDCASE

    CASE s_rtrn:
    CASE s_fnrn:
      cgreturn(op)
      ENDCASE

    CASE s_endproc:
      procdepth := procdepth-1
      setstate(procdepth)   // back to the enclosing function's frame and variables
      ENDCASE

    CASE s_res:
    CASE s_jump:
    { LET l = rdl()
      cgpendingop()
      store(0, ssp-2)
      TEST op=s_jump
      THEN storet(arg1)
      ELSE { movetor(arg1, r1)
             stack(ssp-1)
           }
      { op := rdn()
        UNLESS op=s_stack BREAK
        stack(rdn())
      } REPEAT

      TEST op=s_lab
      THEN { LET m = rdl()
             UNLESS l=m DO genbranch(b_BR, l)
             setlab(m)
             atlabel(m)
             incode := procdepth>0
             op := rdn()
           }
      ELSE { genbranch(b_BR, l)
             incode := FALSE
           }
      LOOP
    }

    // rstack always comes straight after a lab, when cgpendingop() and store(0, ssp-2) have
    // been called
    CASE s_rstack:
      stack(rdn())
      loadt(k_reg, r1)
      ENDCASE

    CASE s_finish:  // stop(0)
    { LET k = ssp
      stack(ssp+3)
      loadt(k_numb, 0)
      loadt(k_numb, 0)
      loadt(k_glob, gn_stop)
      cgapply(s_rtap, k)
      ENDCASE
    }

    CASE s_switchon:
      cgswitch()
      ENDCASE

    CASE s_getbyte:
    CASE s_putbyte:
      cgbyteap(op)
      ENDCASE

    CASE s_global:
      cgglobal(rdn())
      RETURN

    CASE s_datalab:   // a static or a table: (DATALAB Ln) (ITEMN n)*
    { LET lab = rdl()
      op := rdn()
      WHILE op=s_itemn DO
      { !dliste := getblk(0, lab, rdn())
        dliste := !dliste
        lab := 0
        op := rdn()
      }
      LOOP
    }
  }

  op := rdn()
} REPEAT

// ------------------------------------------------------------------
// Operators
// ------------------------------------------------------------------

AND cgpendingop() BE
{ LET pndop = pendingop
  pendingop := s_none

  SWITCHON pndop INTO
  { DEFAULT:
      cgerror("Bad pendingop %n", pndop)
    CASE s_none:
      RETURN

    CASE s_abs:
    CASE s_neg:
    CASE s_not:
      cgmonadic(pndop)
      RETURN

    CASE s_eq: CASE s_ne:
    CASE s_ls: CASE s_gr:
    CASE s_le: CASE s_ge:
      cgrelop(jmpfn(pndop))
      RETURN

    CASE s_add:    cgdyadic(pndop, TRUE);  RETURN
    CASE s_sub:    cgdyadic(pndop, FALSE); RETURN
    CASE s_logand: cgdyadic(pndop, TRUE);  RETURN
    CASE s_logor:  cgdyadic(pndop, TRUE);  RETURN
    CASE s_xor:    cgdyadic(pndop, TRUE);  RETURN
    CASE s_eqv:
    { LET r = ?
      cgdyadic(s_xor, TRUE)
      r := movetoanyr(arg1)
      emit("not r%n,r%n", r, r)
      forgetr(r)
      RETURN
    }

    CASE s_lshift:
    CASE s_rshift:
      cgshift(pndop)
      RETURN

    CASE s_mul:
    { LET n = h2!arg1
      IF h1!arg2=k_numb DO swapargs()
      IF h1!arg1=k_numb & h1!arg2=k_numb DO
      { lose1(k_numb, h2!arg1 * h2!arg2)
        RETURN
      }
      IF h1!arg1=k_numb DO
      { LET n, sh = h2!arg1, -1
        FOR i = 0 TO 30 IF n = (1<<i) DO sh := i
        IF n=0 DO { stack(ssp-1); h1!arg1, h2!arg1 := k_numb, 0; RETURN }
        IF sh>=0 DO
        { // a power of two: shift left
          h2!arg1 := sh
          cgshift(s_lshift)
          RETURN
        }
        IF n=-1 DO
        { LET r = ?
          stack(ssp-1)
          r := movetoanyr(arg1)
          emit("not r%n,r%n,-1", r, r)
          forgetr(r)
          RETURN
        }
      }
      IF h1!arg1=k_numb DO
      { // a constant with few bits: doublings and adds
        LET m, top, pop = ABS h2!arg1, 0, 0
        FOR i = 0 TO 30 UNLESS (m>>i & 1)=0 DO top, pop := i, pop+1
        IF m>0 & top+pop<=16 DO
        { cgmulk(h2!arg1)
          RETURN
        }
      }
      // a := a * b: __mul loops over the bits of a (r1), so a is the top of the stack, as
      // in the SIAL route (often the smaller: in n*f(n-1) the call comes first)
      cghelper("__mul4", 2, 1, m_mul)
      RETURN
    }

    CASE s_div:                 // a := b / a
    CASE s_mod:                 // a := b MOD a
    { LET k = -1
      IF h1!arg1=k_numb & h1!arg2=k_numb & h2!arg1~=0 DO
      { lose1(k_numb, pndop=s_div -> h2!arg2 / h2!arg1, h2!arg2 MOD h2!arg1)
        RETURN
      }
      IF h1!arg1=k_numb FOR i = 0 TO 30 IF h2!arg1 = (1<<i) DO k := i
      IF k>=0 & (pndop=s_div | k<=15) DO
      { cgdivp2(pndop, k)
        RETURN
      }
      cghelper(pndop=s_div -> "__div4", "__mod4", 2, 1, m_div)
      RETURN
    }
  }
}

// b * n for a constant n (arg1) by doublings and adds from the top bit of ABS n down: the
// value stays in its register s, the product is formed in a fresh register r
AND cgmulk(n) BE
{ LET m, top = ABS n, 0
  LET r, s = ?, ?
  FOR i = 0 TO 30 UNLESS (m>>i & 1)=0 DO top := i
  stack(ssp-1)                        // drop n: the value is now arg1
  s := opreg(arg1)
  r := nextfree()
  emit("mov r%n,r%n", r, s)
  FOR i = top-1 TO 0 BY -1 DO
  { emit("add r%n,r%n", r, r)
    UNLESS (m>>i & 1)=0 DO emit("add r%n,r%n", r, s)
  }
  IF n<0 DO emit("not r%n,r%n,-1", r, r)
  forgetr(r)
  h1!arg1, h2!arg1 := k_reg, r
}

// b / n and b MOD n for n = 2**k (k<=15 for MOD), as sial2opc.py's OPT-3: BCPL's / truncates
// towards zero, so a negative b gets n-1 added before an arithmetic shift; b MOD n is b less
// that rounded b with its low k bits cleared. The divisor is arg1, b is arg2.
AND cgdivp2(sop, k) BE
{ LET n = 1<<k
  LET r, s = ?, ?
  IF k=0 DO
  { TEST sop=s_mod THEN lose1(k_numb, 0) ELSE stack(ssp-1)
    RETURN
  }
  stack(ssp-1)                       // drop n: b is now arg1
  r := movetoanyr(arg1)
  TEST sop=s_div
  THEN { LET b = r
         LET c = 0
         UNLESS fits16(n-1) DO
         { c := nextfree()
           ldconst(c, n-1)
         }
         IF c=0 DO r := resultreg(b)              // c is not marked in use
         TEST r=b THEN emit("cmp r%n,r0", r)       // S from b
                  ELSE emit("mov r%n,r%n", r, b)
         TEST c=0 THEN emit("mi.add r%n,r0,%n", r, n-1)
                  ELSE { emit("mi.add r%n,r%n", r, c); forgetr(c) }
         FOR i = 1 TO k DO emit("asr r%n,r%n", r, r)
       }
  ELSE { s := nextfree()
         emit("mov r%n,r%n", s, r)                // S from b
         emit("mi.add r%n,r0,%n", s, n-1)
         emit("and r%n,r0,%n", s, -n)
         emit("sub r%n,r%n", r, s)
         forgetr(s)
       }
  forgetr(r)
  h1!arg1, h2!arg1 := k_reg, r
}

// a dyadic operator with a constant, register or memory right operand
AND cgdyadic(sop, swapable) BE
{ LET k1, n1 = ?, ?
  LET k2, n2 = ?, ?
  LET r, s = ?, ?
  LET mn = sop=s_add    -> "add",
           sop=s_sub    -> "sub",
           sop=s_logand -> "and",
           sop=s_logor  -> "or", "xor"

  IF swapable & h1!arg2=k_numb DO swapargs()
  k1, n1 := h1!arg1, h2!arg1
  k2, n2 := h1!arg2, h2!arg2

  IF k1=k_numb & k2=k_numb DO
  { LET n = sop=s_add    -> n2+n1,
            sop=s_sub    -> n2-n1,
            sop=s_logand -> n2&n1,
            sop=s_logor  -> n2|n1, n2 NEQV n1
    lose1(k_numb, n)
    RETURN
  }

  IF sop=s_sub & k2=k_numb DO
  { // n - x: -x + n
    s := movetoanyr(arg1)
    r := fits16(n2) -> resultreg(s), s   // nextfree below could pick a fresh register
    emit("not r%n,r%n,-1", r, s)
    UNLESS n2=0 TEST fits16(n2)
      THEN emit("add r%n,r0,%n", r, n2)
      ELSE { s := nextfree()
             ldconst(s, n2)
             emit("add r%n,r%n", r, s)
             forgetr(s)
           }
    forgetr(r)
    lose1(k_reg, r)
    RETURN
  }

  IF k1=k_numb DO
  { IF sop=s_sub DO sop, mn, n1 := s_add, "add", -n1
    IF sop=s_add & isvar(arg2)>0 & fits16(n1) DO
    { // a register variable plus a constant: one mov into a temporary
      LET v = isvar(arg2)
      r := nextfree()
      TEST n1=0 THEN emit("mov r%n,r%n", r, v)
                ELSE emit("mov r%n,r%n,%n", r, v, n1)
      forgetr(r)
      lose1(k_reg, r)
      RETURN
    }
    r := movetoanyr(arg2)
    IF n1=0 & (sop=s_add | sop=s_logor | sop=s_xor) DO
    { lose1(k_reg, r)
      RETURN
    }
    TEST fits16(n1)
    THEN emit("%s r%n,r0,%n", mn, r, n1)
    ELSE { s := nextfree()
           ldconst(s, n1)
           forgetr(s)
           emit("%s r%n,r%n", mn, r, s)
         }
    forgetr(r)
    lose1(k_reg, r)
    RETURN
  }

  // a register variable is best the right operand, read where it is
  IF swapable & isvar(arg2)>0 & isvar(arg1)=0 DO swapargs()
  r := movetoanyr(arg2)
  s := opreg(arg1)
  IF swapable & s<=rhi & slave!r~=0 & slave!s=0 DO
  { LET t = r     // keep the variable in r: the result goes in s
    r, s := s, t
  }
  emit("%s r%n,r%n", mn, r, s)
  forgetr(r)
  lose1(k_reg, r)
}

AND cgmonadic(sop) BE
{ LET k, n = h1!arg1, h2!arg1
  LET r = ?
  IF k=k_numb DO
  { h2!arg1 := sop=s_neg -> -n,
               sop=s_abs -> ABS n, ~n
    RETURN
  }
  { LET s = movetoanyr(arg1)
    r := resultreg(s)
    SWITCHON sop INTO
    { CASE s_neg: emit("not r%n,r%n,-1", r, s); ENDCASE
      CASE s_not: emit("not r%n,r%n", r, s);    ENDCASE
      CASE s_abs: TEST r=s THEN emit("cmp r%n,r0", r)
                           ELSE emit("mov r%n,r%n", r, s)   // sets S
                  emit("mi.not r%n,r%n,-1", r, r)
                  ENDCASE
    }
  }
  forgetr(r)
  h1!arg1, h2!arg1 := k_reg, r
}

// lshift and rshift: by a constant, a run of single shifts; otherwise as sial2opc.py does it
AND cgshift(sop) BE
{ LET r = ?
  IF h1!arg1=k_numb DO
  { LET n = h2!arg1
    IF h1!arg2=k_numb DO
    { lose1(k_numb, sop=s_lshift -> h2!arg2<<n, h2!arg2>>n)
      RETURN
    }
    { LET s = movetoanyr(arg2)
      r := s
      IF sop=s_rshift & 0<n<32 DO r := resultreg(s)
      TEST n>=32 | n<0
      THEN emit("mov r%n,r0", r)
      ELSE FOR i = 1 TO n DO
             TEST sop=s_lshift THEN emit("add r%n,r%n", r, r)
                               ELSE emit("lsr r%n,r%n", r, i=1 -> s, r)
    }
    forgetr(r)
    lose1(k_reg, r)
    RETURN
  }
  // a variable distance: the value in r1, the distance in r4; syslib's __lsh_bytes and
  // __rsh_bytes take whole bytes off distances of 8 or more and leave 0-7 to a run of shifts
  { LET l = newlab()
    LET mn = sop=s_lshift -> "add r1,r1", "lsr r1,r1"
    FOR t = tempv TO arg1 BY 3 IF h1!t=k_reg & t~=arg1 & t~=arg2 DO storet(t)
    movetor(arg1, r4)
    movetor(arg2, r1)
    emit("cmp r4,r0,8")
    helperlink(TRUE)
    emit("c.ljsr r13,%s", sop=s_lshift -> "__lsh_bytes", "__rsh_bytes")
    helperlink(FALSE)
    emit("not r4,r4,-1")
    writes("        add pc,r4,"); wrlab(l); writes(" - PC*n")
    ninstr := ninstr+1
    FOR i = 1 TO 7 DO emit(mn)
    setlab(l)
    forgetall()
    lose1(k_reg, r1)
  }
}

// a := a op b by a syslib routine with arguments in r1 and r2. The operand a (arg2 or arg1:
// ra is the register the routine wants it in) goes in ra, the other in rb. clob is the set of
// registers the routine changes (m_div and so on, from opc7_syslib.s): the SS items in them
// are stored first, and only they lose their slave information.
// a syslib helper's call in a leaf function: its return address, in r13, to P!1 before (b TRUE)
// and back after (b FALSE)
AND helperlink(b) BE IF fnleaf DO emit(b -> "sto r13,r11,1", "ld r13,r11,1")

AND cghelper(name, ra, rb, clob) BE
{ FOR t = tempv TO arg1 BY 3
    IF h1!t=k_reg & t~=arg1 & t~=arg2 & (clob>>h2!t & 1)=1 DO storet(t)
  movetor(arg2, ra)
  movetor(arg1, rb)
  helperlink(TRUE)
  emit("ljsr r13,%s", name)
  helperlink(FALSE)
  forgetset(clob)
  lose1(k_reg, r1)
}

// forget the slave information of the registers in set m
AND forgetset(m) BE FOR r = rlo TO rhi UNLESS (m>>r & 1)=0 DO forgetr(r)

// A relation as a value: r := 0, the compare, then r := TRUE if it holds. The register
// must be set before the compare, since every register write sets the flags.
AND cgrelop(f) BE
{ LET r = ?
  f := cgcmp(f, TRUE)
  r := h2!arg1      // cgcmp leaves the result register here
  stack(ssp-1)
  h1!arg1, h2!arg1 := k_reg, r
}

// Compile a compare of arg2 with arg1 for condition f (arg2 f arg1) and return the
// condition to test after it: b_EQ, b_NE, b_LS, b_GE, b_BR (always) or b_NONE (never).
// With value TRUE it makes the value of the relation (as cgrelop needs): it picks a result
// register r, clears it before the compare and sets it to TRUE after, and puts r in h2!arg1.
//
// OPC7 tests = and ~= after cmp (z, nz) and signed < and >= after scmp (mi, pl). The other two
// are found by swapping the operands (a > b is b < a) or, with a constant, by moving it by
// one (a > n is a >= n+1), so each relation is a single compare.
AND cgcmp(f, value) = VALOF
{ LET k1, n1 = h1!arg1, h2!arg1
  LET k2, n2 = h1!arg2, h2!arg2
  LET ra, rb, n = ?, ?, ?
  LET a, b = arg2, arg1     // compare a with b
  LET usereg = FALSE

  IF k1=k_numb & k2=k_numb DO
  { LET t = f=b_EQ -> n2=n1,
            f=b_NE -> n2~=n1,
            f=b_LS -> n2<n1,
            f=b_GE -> n2>=n1,
            f=b_GR -> n2>n1, n2<=n1
    TEST value
    THEN { LET r = nextfree()
           emit("mov r%n,r0,%n", r, t -> -1, 0)
           forgetr(r)
           h1!arg1, h2!arg1 := k_reg, r
           RESULTIS b_NONE
         }
    ELSE RESULTIS t -> b_BR, b_NONE
  }

  // a constant goes on the right where it can be an immediate
  IF k2=k_numb DO
  { a, b := arg1, arg2
    f := f=b_LS -> b_GR,
         f=b_GR -> b_LS,
         f=b_LE -> b_GE,
         f=b_GE -> b_LE, f
  }

  // now (a f b) with a not a constant
  IF h1!b=k_numb DO
  { n := h2!b
    IF f=b_GR | f=b_LE DO
    { // a > n is a >= n+1, a <= n is a < n+1
      TEST n=maxint
      THEN { // a > maxint is never true, a <= maxint always
             LET always = f=b_LE
             TEST value
             THEN { LET r = nextfree()
                    emit("mov r%n,r0,%n", r, always -> -1, 0)
                    forgetr(r)
                    h1!arg1, h2!arg1 := k_reg, r
                    RESULTIS b_NONE
                  }
             ELSE RESULTIS always -> b_BR, b_NONE
           }
      ELSE { n := n+1
             f := f=b_GR -> b_GE, b_LS
           }
    }
    usereg := NOT fits16(n)
  }

  IF f=b_GR | f=b_LE DO
  { // both in registers: a > b is b < a, a <= b is b >= a
    LET t = a
    a, b := b, t
    f := f=b_GR -> b_LS, b_GE
  }

  ra := opreg(a)
  TEST h1!b=k_numb & NOT usereg
  THEN rb := -1
  ELSE TEST h1!b=k_numb
       THEN { rb := nextfree(); ldconst(rb, n); forgetr(rb) }
       ELSE rb := opreg(b)

  IF value DO
  { LET r = choosereg(c_regs & NOT (regsinuse() | regswithinfo() |
                                     1<<ra | (rb>0 -> 1<<rb, 0)))
    IF r=0 DO r := choosereg(c_regs & NOT (regsinuse() | 1<<ra | (rb>0 -> 1<<rb, 0)))
    emit("mov r%n,r0", r)
    forgetr(r)
    TEST rb<0
    THEN emit("%s r%n,r0,%n", (f=b_EQ | f=b_NE -> "cmp", "scmp"), ra, n)
    ELSE emit("%s r%n,r%n", (f=b_EQ | f=b_NE -> "cmp", "scmp"), ra, rb)
    writes("        "); wrpred(f); writef("mov r%n,r0,-1*n", r)
    ninstr := ninstr+1
    h1!arg1, h2!arg1 := k_reg, r
    RESULTIS f
  }

  TEST rb<0
  THEN emit("%s r%n,r0,%n", (f=b_EQ | f=b_NE -> "cmp", "scmp"), ra, n)
  ELSE emit("%s r%n,r%n", (f=b_EQ | f=b_NE -> "cmp", "scmp"), ra, rb)
  RESULTIS f
}

AND jmpfn(sop) = VALOF SWITCHON sop INTO
{ DEFAULT:   RESULTIS -1
  CASE s_eq: RESULTIS b_EQ
  CASE s_ne: RESULTIS b_NE
  CASE s_ls: RESULTIS b_LS
  CASE s_gr: RESULTIS b_GR
  CASE s_le: RESULTIS b_LE
  CASE s_ge: RESULTIS b_GE
}

AND compjfn(f) = f=b_EQ -> b_NE,
                 f=b_NE -> b_EQ,
                 f=b_LS -> b_GE,
                 f=b_GE -> b_LS,
                 f=b_GR -> b_LE,
                 f=b_LE -> b_GR, f

// JT and JF
AND cgjump(b, l) BE
{ LET f = jmpfn(pendingop)
  IF f<0 DO
  { loadt(k_numb, 0)
    f := b_NE
  }
  pendingop := s_none
  UNLESS b DO f := compjfn(f)
  store(0, ssp-3)
  f := cgcmp(f, FALSE)
  UNLESS f=b_NONE DO genbranch(f, l)
  stack(ssp-2)
}

AND genbranch(f, l) BE IF incode DO
{ mergejump(l)
  writes("        ")
  wrpred(f)
  writes("lmov pc,")
  wrlab(l)
  newline()
  ninstr := ninstr+1
  IF f=b_BR DO incode := FALSE
}

// ------------------------------------------------------------------
// Moving items to registers
// ------------------------------------------------------------------

AND movetoanyr(a) = VALOF
{ LET usedregs = regsinuse()
  LET k, n = h1!a, h2!a
  LET poss = ?

  IF k=k_reg RESULTIS n

  // slaved registers that are free
  poss := class(a) & c_regs & NOT usedregs
  UNLESS poss=0 RESULTIS movetor(a, choosereg(poss))

  // free registers with no information
  poss := c_regs & NOT (usedregs | regswithinfo())
  UNLESS poss=0 RESULTIS movetor(a, choosereg(poss))

  // free registers
  poss := c_regs & NOT usedregs
  UNLESS poss=0 RESULTIS movetor(a, choosereg(poss))

  // all registers in use: store the oldest
  FOR t = tempv TO arg1 BY 3 DO
    IF regusedby(t)>=0 DO
    { storet(t)
      BREAK
    }
} REPEAT

AND movetor(a, r) = VALOF
{ LET k, n = h1!a, h2!a
  LET cl = ?

  IF k=k_reg & n=r RESULTIS r

  // free register r if necessary
  UNLESS regusedby(a)=r DO
  { freereg(r)
    k, n := h1!a, h2!a
  }

  cl := class(a)

  UNLESS (cl & c_cr)=0 DO
  { // the value is already in a register
    LET s = choosereg(cl & c_regs)
    UNLESS (cl>>r & 1)=1 DO
    { emit("mov r%n,r%n", r, s)
      moveinfo(s, r)
    }
    h1!a, h2!a := k_reg, r
    RESULTIS r
  }

  SWITCHON k INTO
  { DEFAULT:
      cgerror("unknown type k=%n in movetor", k)
      ENDCASE

    CASE k_numb:
      ldconst(r, n)
      ENDCASE

    CASE k_loc:
    { LET v = vregof(n)
      TEST v>0 THEN emit("mov r%n,r%n", r, v)
               ELSE emit("ld r%n,r11,%n", r, fslot(n))
      ENDCASE
    }

    CASE k_glob:
      emit("ld r%n,r12,%n", r, n)
      ENDCASE

    CASE k_lab:
      writef("        lld r%n,", r); wrlab(n); newline()
      ninstr := ninstr+1
      ENDCASE

    CASE k_lvloc:
      emit("mov r%n,r11,%n", r, fslot(n))
      ENDCASE

    CASE k_lvglob:
      emit("mov r%n,r12,%n", r, n)
      ENDCASE

    CASE k_lvlab:
    CASE k_fnlab:
      writef("        lmov r%n,", r); wrlab(n); newline()
      ninstr := ninstr+1
      ENDCASE
  }
  forgetr(r)
  remem(r, k, n)
  h1!a, h2!a := k_reg, r
  RESULTIS r
}

// The register for the result of an operation on a value movetoanyr has put in r: r itself
// if it holds no variable; otherwise a free register holding nothing, so that r keeps its
// variable for later (r if there is none)
AND resultreg(r) = VALOF
{ LET poss = ?
  IF r>rhi RESULTIS nextfree()      // a register variable: never the result
  IF slave!r=0 RESULTIS r
  poss := c_regs & NOT (regsinuse() | regswithinfo())
  RESULTIS poss=0 -> r, choosereg(poss)
}

// A register holding the value of SS item a, to be read only: a register variable's own
// register, otherwise as movetoanyr
AND opreg(a) = VALOF
{ LET v = isvar(a)
  RESULTIS v>0 -> v, movetoanyr(a)
}

// the register of a register variable item, or 0
AND isvar(a) = h1!a=k_loc -> vregof(h2!a), 0

AND vregof(n) = VALOF
{ FOR i = 0 TO nvregs-1 IF vslotv!i=n RESULTIS rvlo+i
  RESULTIS 0
}

// the frame offset of OCODE slot n
AND fslot(n) = n<fnargend -> n, n+fnshift

// make the function at nesting depth d current (0: none)
AND setstate(d) BE
{ LET p = fstate + d*8
  fnargend, fnshift, minllp := p!0, p!1, p!2
  vslotv := p+3
  fnleaf := p!7
}

AND choosereg(regs) = VALOF
{ FOR r = rlo TO rhi UNLESS (regs>>r & 1)=0 RESULTIS r
  RESULTIS 0
}

AND nextfree() = VALOF
{ LET r = choosereg(c_regs & NOT (regswithinfo() | regsinuse()))
  IF r=0 DO r := choosereg(c_regs & NOT regsinuse())
  IF r=0 DO
  { // every register holds an SS item: store the oldest
    FOR t = tempv TO arg1 BY 3 IF regusedby(t)>=0 DO { storet(t); BREAK }
    r := choosereg(c_regs & NOT regsinuse())
  }
  forgetr(r)
  RESULTIS r
}

AND regusedby(a) = h1!a=k_reg -> h2!a, -1

AND isfree(r) = VALOF
{ FOR t = tempv TO arg1 BY 3 IF regusedby(t)=r RESULTIS FALSE
  RESULTIS TRUE
}

// Free register r by storing the SS item (if any) that uses it
AND freereg(r) BE
  FOR t = tempv TO arg1 BY 3 IF regusedby(t)=r DO
  { storet(t)
    BREAK
  }

// Store the value of an SS item in its true stack location
AND storet(a) BE
{ LET s = h3!a
  LET r = ?
  IF h1!a=k_loc & h2!a=s RETURN
  { LET v = vregof(s)
    TEST v>0
    THEN { r := opreg(a)              // a register variable's slot: into its register
           UNLESS r=v DO emit("mov r%n,r%n", v, r)
           forgetvar(k_loc, s)
         }
    ELSE { r := movetoanyr(a)
           emit("sto r%n,r11,%n", r, fslot(s))
           forgetvar(k_loc, s)
           remem(r, k_loc, s)
         }
  }
  h1!a, h2!a := k_loc, s
}

// ------------------------------------------------------------------
// Memory
// ------------------------------------------------------------------

// RV: a!n with a constant n uses the load's offset
AND cgrv() BE
{ LET r = ?
  IF pendingop=s_add DO
  { IF h1!arg2=k_numb DO swapargs()
    IF h1!arg1=k_numb & fits16(h2!arg1) DO
    { LET n = h2!arg1
      LET d = ?
      r := opreg(arg2)
      d := resultreg(r)
      emit("ld r%n,r%n,%n", d, r, n)
      forgetr(d)
      lose1(k_reg, d)
      pendingop := s_none
      RETURN
    }
  }
  cgpendingop()
  { LET d = ?
    r := opreg(arg1)
    d := resultreg(r)
    emit("ld r%n,r%n", d, r)
    forgetr(d)
    h1!arg1, h2!arg1 := k_reg, d
  }
}

// STIND: arg2 is the value, arg1 the address
AND cgstind() BE
{ LET ra, rv = ?, ?
  IF pendingop=s_add DO
  { IF h1!arg2=k_numb DO swapargs()
    IF h1!arg1=k_numb & fits16(h2!arg1) DO
    { LET n = h2!arg1
      ra := opreg(arg2)
      TEST ra>rhi THEN lose1(k_numb, 0)    // nothing to keep the variable's register
                  ELSE lose1(k_reg, ra)
      rv := opreg(arg2)
      emit("sto r%n,r%n,%n", rv, ra, n)
      stack(ssp-2)
      pendingop := s_none
      forgetallvars()
      RETURN
    }
  }
  cgpendingop()
  ra := opreg(arg1)
  rv := opreg(arg2)
  emit("sto r%n,r%n", rv, ra)
  stack(ssp-2)
  forgetallvars()
}

// Store the top SS item in (k, n): a local, a global or a static
AND storein(k, n) BE
{ LET r = ?
  IF k=k_loc & vregof(n)>0 DO
  { storevar(n, vregof(n))
    RETURN
  }
  cgpendingop()
  r := movetoanyr(arg1)
  SWITCHON k INTO
  { DEFAULT:
      cgerror("in storein %n", k)
    CASE k_loc:
      emit("sto r%n,r11,%n", r, fslot(n))
      ENDCASE
    CASE k_glob:
      emit("sto r%n,r12,%n", r, n)
      ENDCASE
    CASE k_lab:
      writef("        lsto r%n,", r); wrlab(n); newline()
      ninstr := ninstr+1
      ENDCASE
  }
  forgetvar(k, n)
  remem(r, k, n)
  stack(ssp-1)
}

// SP n for a register variable v: x := x op y (op one of + - & | NEQV, y a constant or any
// item, or y op x for all but -) is done in v; otherwise the value goes into v
AND storevar(n, v) BE
{ LET sop = pendingop
  IF sop=s_add | sop=s_sub | sop=s_logand | sop=s_logor | sop=s_xor DO
  { IF sop~=s_sub & h1!arg1=k_loc & h2!arg1=n DO swapargs()
    IF h1!arg2=k_loc & h2!arg2=n DO
    { LET mn = sop=s_add    -> "add",
               sop=s_sub    -> "sub",
               sop=s_logand -> "and",
               sop=s_logor  -> "or", "xor"
      TEST h1!arg1=k_numb & fits16(h2!arg1) & fits16(-h2!arg1)
      THEN { LET c = h2!arg1
             IF sop=s_sub DO mn, c := "add", -c
             TEST c=0 & (sop=s_add | sop=s_sub | sop=s_logor | sop=s_xor)
             THEN { }
             ELSE emit("%s r%n,r0,%n", mn, v, c)
           }
      ELSE emit("%s r%n,r%n", mn, v, opreg(arg1))
      pendingop := s_none
      stack(ssp-2)
      RETURN
    }
  }
  cgpendingop()
  { LET r = opreg(arg1)
    UNLESS r=v DO emit("mov r%n,r%n", v, r)
  }
  stack(ssp-1)
}

// GETBYTE (a := b % a) and PUTBYTE (b % a := c), inline. A constant byte number (s%0, s%1...):
// a load and bperm. Otherwise, in the registers syslib's __gbyt4 and __pbyt4 use (r2 the address,
// r1 the byte number, r3 the byte to put; r1-r4 changed), with bext and bdep (05/12/2026), which
// take the byte number's bottom two bits from their destination register.
AND cgbyteap(sop) BE
{ cgpendingop()
  IF h1!arg1=k_numb & h2!arg1>=0 & fits16(h2!arg1>>2) DO
  { LET off, lane = h2!arg1>>2, h2!arg1 & 3
    TEST sop=s_getbyte
    THEN { LET r = opreg(arg2)
           LET d = resultreg(r)
           emit("ld r%n,r%n,%n", d, r, off)
           emit("bperm r%n,r%n,0x444%n", d, d, lane)    // byte lane to bits 0-7, the rest 0
           forgetr(d)
           lose1(k_reg, d)
         }
    ELSE { LET arg3 = arg2-3
           LET keep, put = #x3210, #x4444              // bperm controls: a nibble a byte
           IF arg3<tempv DO cgerror("putbyte: value not in the SS")
           FOR t = tempv TO arg1 BY 3                  // r1 and r4 are used here
             IF h1!t=k_reg & t~=arg2 & t~=arg3 & (#x12>>h2!t & 1)=1 DO storet(t)
           movetor(arg3, r3)
           movetor(arg2, r2)
           keep := keep | 4<<(lane*4)                  // the word, its byte lane 0
           put := put & NOT (#xF<<(lane*4))            // the new byte (bits 0-7) in that lane
           emit("ld r4,r2,%n", off)
           emit("bperm r4,r4,0x%x4", keep)
           emit("bperm r1,r3,0x%x4", put)
           emit("or r4,r1")
           emit("sto r4,r2,%n", off)
           forgetset(#x12)
           forgetallvars()          // memory has changed
           stack(ssp-3)
         }
    RETURN
  }
  TEST sop=s_getbyte
  THEN { FOR t = tempv TO arg1 BY 3
           IF h1!t=k_reg & t~=arg1 & t~=arg2 & (#x0A>>h2!t & 1)=1 DO storet(t)
         movetor(arg2, r2)
         movetor(arg1, r1)
         emit("asr r3,r1")            // the word offset (the byte number may be negative)
         emit("asr r3,r3")
         emit("add r3,r2")
         emit("ld r3,r3")
         emit("bext r1,r3")           // byte r1&3 of the word
         forgetset(#x0A)
         lose1(k_reg, r1)
       }
  ELSE { LET arg3 = arg2-3
         FOR t = tempv TO arg1 BY 3
           IF h1!t=k_reg & t~=arg1 & t~=arg2 & t~=arg3 & (m_pbyt>>h2!t & 1)=1 DO storet(t)
         IF arg3<tempv DO cgerror("putbyte: value not in the SS")
         movetor(arg3, r3)
         movetor(arg2, r2)
         movetor(arg1, r1)
         emit("asr r4,r1")
         emit("asr r4,r4")
         emit("add r4,r2")            // the word's address
         emit("mov r2,r1")
         emit("bdep r2,r0,255")       // the byte's mask
         emit("bdep r1,r3")           // the new byte in its place
         emit("not r2,r2")
         emit("ld r3,r4")
         emit("and r3,r2")
         emit("or r3,r1")
         emit("sto r3,r4")
         forgetset(m_pbyt)
         forgetallvars()          // memory has changed
         stack(ssp-3)
       }
}

// ------------------------------------------------------------------
// Functions
// ------------------------------------------------------------------

AND cgentry(l, n) BE
{ LET v = VEC 64/bytesperword
  v%0 := n<=64 -> n, 64
  FOR i = 1 TO n DO
  { LET c = rdn()
    IF i<=64 DO v%i := c
  }
  writef("## Entry: %s*n", v)
  IF n=5 & v%1='s' & v%2='t' & v%3='a' & v%4='r' & v%5='t' DO
    writef("__start:*n")
  // the label sial2opc.py gives the function, <section>_<name>, if the name allows it
  // (bcpllib's BLIB_abort fills the unused entries of the global vector)
  { LET ok = n<=64
    FOR i = 1 TO v%0 UNLESS 'a'<=v%i<='z' | 'A'<=v%i<='Z' | '0'<=v%i<='9' | v%i='_' DO ok := FALSE
    IF ok DO writef("%s_%s:*n", sectname, v)
  }
  setlab(l)
  forgetall()
  incode := TRUE
}

// SAVE n: n=3 a function with no arguments, n=4 one argument and so on. The caller has set
// r11 to the new P and stored the old P at P!0; arguments 1-3 are in r1-r3, the rest in the
// frame. The return address (r13) goes to P!1 unless the look-ahead found no call in the
// function itself (a leaf, fnleaf: 02/12/2026), where r13 keeps it to the end; a leaf's helper
// calls save and reload it around themselves (helperlink). A function with arithmetic that may
// call a helper (* / MOD << >>) inside a loop is not made a leaf.
// The look-ahead (scanfn) chooses up to four locals to keep in r5-r8; the registers
// used are saved at P!n onwards (and restored by cgreturn), and the slots from n up move up to
// make room (fslot). Arguments go to their registers or to the frame.
AND cgsave(n) BE
{ LET st = fstate + procdepth*8
  IF procdepth>=maxdepth DO cgerror("Functions nested too deeply")
  FOR i = 0 TO nvregs-1 DO st!(3+i) := 0
  st!0, st!1 := n, 0
  scanfn(st, n)
  setstate(procdepth)
  UNLESS fnleaf DO emit("sto r13,r11,1")
  FOR i = 0 TO fnshift-1 DO emit("sto r%n,r11,%n", rvlo+i, n+i)
  FOR i = 0 TO n-4 DO
  { LET slot = 3+i
    LET v = vregof(slot)
    TEST i<3
    THEN TEST v>0
         THEN emit("mov r%n,r%n", v, argreg(i))
         ELSE { emit("sto r%n,r11,%n", argreg(i), slot)
                remem(argreg(i), k_loc, slot)
              }
    ELSE IF v>0 DO emit("ld r%n,r11,%n", v, slot)
  }
  initstack(n)
}

// The look-ahead for a function, from just after its SAVE to its ENDPROC (the OCODE is in the
// front end's buffer: rdn reads at obufp, restored after). The first pass finds the lowest
// local whose address the function takes (LLP n: minllp, st!2), the loops (a jump back to a
// LAB) and, for an outermost function, the label flags for mergejump. The second counts the
// uses (LP, SP) of each local, 8 times over for each loop around them. The locals with the
// most uses, below minllp, become register variables (st!1 of them, slots in st!3...),
// unless the function uses level (global 15), as longjump would not restore them.
AND scanfn(st, n) BE
{ LET savep = obufp
  LET labpos = getvec(labnumber)
  LET loopv = getvec(2*maxloops)
  LET ucount = getvec(255)
  LET min = ?
  IF labpos=0 | loopv=0 | ucount=0 DO cgerror("No space for the look-ahead")
  FOR i = 0 TO labnumber DO labpos!i := -1
  FOR i = 0 TO 255 DO ucount!i := 0
  loopv!0 := 0
  outerscan := procdepth=1
  scanlevel := FALSE
  scancall := FALSE
  min := scanpass(1, labpos, loopv, ucount)
  obufp := savep
  scanpass(2, labpos, loopv, ucount)
  obufp := savep
  st!2 := min
  UNLESS scanlevel FOR i = 0 TO nvregs-1 DO
  { LET best, bestn = 5, 0          // worth a register: more than 5 (weighted) uses
    FOR slot = 3 TO 255 IF slot<min & ucount!slot>best DO best, bestn := ucount!slot, slot
    IF bestn=0 BREAK
    st!(3+i) := bestn
    ucount!bestn := 0
    st!1 := i+1
  }
  st!7 := NOT scancall
  freevec(labpos)
  freevec(loopv)
  freevec(ucount)
}

// one pass of scanfn's look-ahead: the lowest LLP operand of the function itself (maxint if
// none, 0 after an op it does not know)
AND scanpass(pass, labpos, loopv, ucount) = VALOF
{ LET min, depth = maxint, 0
  LET lastln, lnval = FALSE, 0   // the op before was LN lnval (a constant operand)
  { LET pos = obufp
    LET op = rdn()
    LET w = 1
    LET wasln, wasval = lastln, lnval
    IF pass=2 DO
    { LET d = 0
      FOR i = 1 TO loopv!0 IF loopv!(2*i-1)<=pos<=loopv!(2*i) DO d := d+1
      w := d=0 -> 1, d=1 -> 8, d=2 -> 64, 512
    }
    lastln := FALSE
    SWITCHON op INTO
    { DEFAULT:
        min := 0
        scancall := TRUE      // stopped early: assume a call
        BREAK
      CASE 0: CASE s_global: CASE s_section: CASE s_needs:
        BREAK
      CASE s_endproc:
        IF depth=0 BREAK
        depth := depth-1
        ENDCASE
      CASE s_entry:
      { LET l = rdn()
        IF pass=1 & outerscan DO labflag!l := labflag!l | lf_back
        FOR i = 1 TO rdn() DO rdn()
        depth := depth+1
        ENDCASE
      }
      CASE s_llp:             // a local's address: never a leaf, as the function may set its
      { LET n = rdn()         // own return through it (longjump: P!0 and P!1; 05/12/2026)
        IF depth=0 DO
        { IF n<min DO min := n
          scancall := TRUE
        }
        ENDCASE
      }
      CASE s_lg:
        IF rdn()=15 & depth=0 DO scanlevel := TRUE
        ENDCASE
      CASE s_lp: CASE s_sp:
      { LET n = rdn()
        IF pass=2 & depth=0 & 0<=n<=255 DO ucount!n := ucount!n + w
        ENDCASE
      }
      CASE s_lstr: CASE s_comment:
        FOR i = 1 TO rdn() DO rdn()
        ENDCASE
      CASE s_switchon:
      { LET n = rdn()
        scanref(rdn(), pos, pass, depth, labpos, loopv)
        FOR i = 1 TO n DO
        { rdn()
          scanref(rdn(), pos, pass, depth, labpos, loopv)
        }
        ENDCASE
      }
      CASE s_lab:
      { LET l = rdn()
        IF depth=0 DO labpos!l := pos
        IF pass=1 & outerscan DO labflag!l := labflag!l | lf_def
        ENDCASE
      }
      CASE s_jt: CASE s_jf: CASE s_res: CASE s_jump:
        scanref(rdn(), pos, pass, depth, labpos, loopv)
        ENDCASE
      CASE s_lf: CASE s_ll: CASE s_lll: CASE s_sl: CASE s_datalab:
      { LET l = rdn()
        IF pass=1 & outerscan DO labflag!l := labflag!l | lf_back
        ENDCASE
      }
      CASE s_fnap: CASE s_rtap:
        IF depth=0 DO scancall := TRUE
        rdn()
        ENDCASE
      CASE s_finish:          // stop(0): a call
        IF depth=0 DO scancall := TRUE
        ENDCASE
      CASE s_ln:
        lnval := rdn()
        lastln := TRUE
        ENDCASE
      CASE s_llg: CASE s_sg:
      CASE s_stack: CASE s_save: CASE s_rstack:
      CASE s_itemn:
        rdn()
        ENDCASE
      CASE s_mul: CASE s_div: CASE s_mod: CASE s_lshift: CASE s_rshift:
        // operations that call a syslib helper: inside a loop, the function is not made a
        // leaf (each helper call would save and reload r13; once at entry is cheaper there).
        // Not those done inline: * and shifts by a constant, / and MOD by a power of 2 (the
        // constant is the LN just before)
        IF pass=2 & depth=0 & w>1 UNLESS wasln & (op=s_mul | op=s_lshift | op=s_rshift |
                                                  op=s_div & pow2(wasval)<=30 |
                                                  op=s_mod & pow2(wasval)<=15) DO
          scancall := TRUE
        ENDCASE
      CASE s_true: CASE s_false: CASE s_stind: CASE s_rv:
      CASE s_getbyte: CASE s_putbyte:           // inline (bext, bdep: 05/12/2026)
      CASE s_add: CASE s_sub:
      CASE s_eq: CASE s_ne: CASE s_ls: CASE s_gr: CASE s_le: CASE s_ge:
      CASE s_logand: CASE s_logor:
      CASE s_eqv: CASE s_xor: CASE s_not: CASE s_neg: CASE s_abs:
      CASE s_goto: CASE s_query: CASE s_store: CASE s_fnrn: CASE s_rtrn:
        ENDCASE
    }
  } REPEAT
  RESULTIS min
}

// i if n is 2**i (0 to 30), else 99
AND pow2(n) = VALOF
{ FOR i = 0 TO 30 IF n = (1<<i) RESULTIS i
  RESULTIS 99
}

// a jump to label l at position pos in the look-ahead: if its LAB has been seen it is a jump
// back, so the label is flagged (outermost function) and, in the function itself, the
// positions from the LAB to here are a loop
AND scanref(l, pos, pass, depth, labpos, loopv) BE IF pass=1 DO
{ IF outerscan & (labflag!l & lf_def)~=0 DO labflag!l := labflag!l | lf_back
  IF depth=0 & labpos!l>=0 & loopv!0<maxloops DO
  { LET i = loopv!0 + 1
    loopv!0 := i
    loopv!(2*i-1), loopv!(2*i) := labpos!l, pos
  }
}

// The registers' contents across forward jumps. At a jump to an OCODE label not yet set,
// labstate!l keeps what the registers hold, intersected with what they held at earlier
// jumps to l: a list of (link, k, n, r) blocks. At the label (atlabel) that is intersected
// with the fall-through state; a label reached by a backward jump, or used as a value,
// forgets everything as before.
AND mergejump(l) BE
  IF labv!l=-1 & (labflag!l & (lf_def|lf_back))=lf_def DO
  TEST (labflag!l & lf_jumped)=0
  THEN { LET list = 0
         FOR r = rlo TO rhi DO
         { LET p = slave!r
           UNTIL p=0 DO
           { list := getblk(list, h2!p, h3!p)
             h4!list := r
             p := !p
           }
         }
         labstate!l := list
         labflag!l := labflag!l | lf_jumped
       }
  ELSE { LET a = @labstate!l      // keep the entries still true now
         UNTIL !a=0 DO
         { LET p = !a
           TEST isinslave(h4!p, h2!p, h3!p)
           THEN a := p
           ELSE { !a := !p
                  freeblk(p)
                }
         }
       }

// The slave state at label l, just set: see mergejump
AND atlabel(l) BE
{ LET list = labstate!l
  LET jumped = (labflag!l & lf_jumped)~=0
  labstate!l := 0
  TEST (labflag!l & (lf_def|lf_back))~=lf_def
  THEN forgetall()
  ELSE TEST jumped
       THEN { TEST incode
              THEN // keep what both the jumps and the fall-through agree on
                   FOR r = rlo TO rhi DO
                   { LET a = @slave!r
                     UNTIL !a=0 DO
                     { LET p = !a
                       TEST inlist(list, r, h2!p, h3!p)
                       THEN a := p
                       ELSE { !a := !p
                              freeblk(p)
                            }
                     }
                   }
              ELSE { forgetall()
                     { LET p = list
                       UNTIL p=0 DO
                       { remem(h4!p, h2!p, h3!p)
                         p := !p
                       }
                     }
                   }
            }
       ELSE UNLESS incode DO forgetall()   // no jumps: the fall-through state, if any
  UNTIL list=0 DO
  { LET p = list
    list := !p
    freeblk(p)
  }
}

AND inlist(p, r, k, n) = VALOF
{ UNTIL p=0 DO
  { IF h4!p=r & h2!p=k & h3!p=n RESULTIS TRUE
    p := !p
  }
  RESULTIS FALSE
}

AND argreg(i) = i+1        // arguments 1-3 in r1-r3

// Function or routine call: the function is arg1, the arguments are at k+3 onwards.
// Arguments 4 onwards go in the frame, 1-3 in r1-r3, the function in r4 unless it is a label;
// then P!K := P and P := P+K (K the frame offset of k), and jsr. Register variables (r5-r8)
// are kept by the callee; r1-r4 are not.
AND cgapply(sop, k) BE
{ LET sa1 = k+3
  LET nargs = ssp-1-sa1
  LET nreg = nargs>3 -> 3, nargs
  LET done = 0                 // bit i set: argument i is in its register
  cgpendingop()

  // arguments 4 onwards in the frame (memory, even where the slot is a register variable's)
  FOR i = 3 TO nargs-1 DO
  { LET p = sa1+i
    LET t = argitem(p)
    TEST t=0
    THEN { LET v = vregof(p)
           UNLESS v=0 DO emit("sto r%n,r11,%n", v, fslot(p))
         }
    ELSE UNLESS h1!t=k_loc & h2!t=p & vregof(p)=0 DO   // (already there)
         { LET r = opreg(t)
           emit("sto r%n,r11,%n", r, fslot(p))
           h1!t, h2!t := k_numb, 0    // done with: its register is free
         }
  }
  // the register items below the arguments go in the frame
  FOR t = tempv TO arg2 BY 3 DO
  { IF h3!t>=k BREAK
    IF h1!t=k_reg DO storet(t)
  }

  // the function in r4, unless it is a label
  UNLESS h1!arg1=k_fnlab DO movetor(arg1, r4)

  // each argument to its register: first those whose register no other item is using,
  // until none is left; then any left (movetor stores what is in the way)
  { LET progress = FALSE
    IF done = (1<<nreg)-1 BREAK
    FOR i = 0 TO nreg-1 IF (done>>i & 1)=0 DO
    { LET r = argreg(i)
      LET t = argitem(sa1+i)
      IF isfree(r) | t~=0 & regusedby(t)=r DO
      { argtoreg(t, r, sa1+i)
        done := done | 1<<i
        progress := TRUE
      }
    }
    UNLESS progress DO
      FOR i = 0 TO nreg-1 IF (done>>i & 1)=0 DO
      { argtoreg(argitem(sa1+i), argreg(i), sa1+i)
        done := done | 1<<i
        BREAK
      }
  } REPEAT

  emit("sto r11,r11,%n", fslot(k))
  emit("add r11,r0,%n", fslot(k))
  TEST h1!arg1=k_fnlab
  THEN { writes("        ljsr r13,"); wrlab(h2!arg1); newline()
         ninstr := ninstr+1
       }
  ELSE emit("jsr r13,r4")
  forgetall()
  stack(k)
  IF sop=s_fnap DO loadt(k_reg, r1)
}

// argument at stack position p to register r: SS item t, or from the frame if t is 0
AND argtoreg(t, r, p) BE TEST t=0
THEN { LET v = vregof(p)
       freereg(r)
       TEST v>0 THEN emit("mov r%n,r%n", r, v)
                ELSE emit("ld r%n,r11,%n", r, fslot(p))
       forgetr(r)
     }
ELSE movetor(t, r)

// the SS item for stack position p, or 0
AND argitem(p) = VALOF
{ FOR t = tempv TO arg2 BY 3 IF h3!t=p RESULTIS t
  RESULTIS 0
}

AND cgreturn(sop) BE
{ cgpendingop()
  IF incode DO
  { IF sop=s_fnrn DO
    { movetor(arg1, r1)
      stack(ssp-1)
    }
    FOR i = 0 TO fnshift-1 DO emit("ld r%n,r11,%n", rvlo+i, fnargend+i)
    UNLESS fnleaf DO emit("ld r13,r11,1")
    emit("ld r11,r11")
    emit("mov pc,r13")
  }
  incode := FALSE
  initstack(ssp)
}

// SWITCHON n dlab (k l)*: the cases sorted, then a jump table if they are dense enough,
// otherwise a binary chop down to short chains of compares. The value is in r1.
AND cgswitch() BE
{ LET n = rdn()
  LET dlab = rdl()
  LET ck = getvec(n)
  LET cl = getvec(n)
  FOR i = 1 TO n DO
  { ck!i := rdn()
    cl!i := rdl()
  }
  cgpendingop()
  store(0, ssp-2)
  movetor(arg1, r1)
  forgetall()
  stack(ssp-1)
  FOR i = 2 TO n DO                    // insertion sort by case value
  { LET k, l, j = ck!i, cl!i, i-1
    WHILE j>=1 & ck!j>k DO
    { ck!(j+1), cl!(j+1) := ck!j, cl!j
      j := j-1
    }
    ck!(j+1), cl!(j+1) := k, l
  }
  swchop(ck, cl, 1, n, dlab)
  genbranch(b_BR, dlab)
  freevec(ck)
  freevec(cl)
}

// cases a to b: r1 - lo, an unsigned compare with the range (the default if outside), then
// ld pc from the table
AND swtable(ck, cl, a, b, dlab) BE
{ LET lo, range = ck!a, ck!b-ck!a+1
  LET tl, p = newlab(), a
  UNLESS lo=0 DO emit("sub r1,r0,%n", lo)
  emit("cmp r1,r0,%n", range)
  genbranch(b_CS, dlab)
  writes("        add r1,pc,"); wrlab(tl); writes(" - PC*n")   // the table, wherever the code is
  emit("ld pc,r1")
  ninstr := ninstr+1
  incode := FALSE
  setlab(tl)
  FOR v = lo TO ck!b DO
  { writes("        WORD ")
    TEST ck!p=v
    THEN { wrlab(cl!p); mergejump(cl!p); p := p+1 }
    ELSE { wrlab(dlab); mergejump(dlab) }
    newline()
  }
}

// cases a to b: a jump table if there are at least 4 and they fill at least a third of their
// range; up to 4 as compares (falling through when none matches); otherwise a test against
// the middle value sending the lower half to a label of its own
AND swchop(ck, cl, a, b, dlab) BE TEST b-a >= 3 & fits16(ck!a) & fits16(ck!b) &
                                       ck!b-ck!a < 3*(b-a+1)
THEN swtable(ck, cl, a, b, dlab)
ELSE TEST b-a < 4
THEN FOR i = a TO b DO
     { swcmp("cmp", ck!i)
       genbranch(b_EQ, cl!i)
     }
ELSE { LET m = (a+b+1)/2
       LET l = newlab()
       swcmp("scmp", ck!m)
       genbranch(b_LS, l)               // r1 < ck!m: cases a to m-1
       swchop(ck, cl, m, b, dlab)
       genbranch(b_BR, dlab)
       incode := TRUE
       setlab(l)
       swchop(ck, cl, a, m-1, dlab)
     }

AND swcmp(mn, k) BE TEST fits16(k)
THEN emit("%s r1,r0,%n", mn, k)
ELSE { ldconst(r2, k)
       emit("%s r1,r2", mn)
     }

// ------------------------------------------------------------------
// Data
// ------------------------------------------------------------------

// LSTR n c1 ... cn: a string in the data list, packed as opc7asm.py packs PBSTRING (byte i
// of the word in bits 8i+7..8i, the length first)
AND cgstring(n) BE
{ LET lab = newlab()
  LET w, b = n, 1      // the word being packed, the next byte in it
  loadt(k_lvlab, lab)
  FOR i = 1 TO n DO
  { IF b=4 DO
    { !dliste := getblk(0, lab, w)
      dliste := !dliste
      lab, w, b := 0, 0, 0
    }
    w := w | (rdn() & 255) << (8*b)
    b := b+1
  }
  !dliste := getblk(0, lab, w)
  dliste := !dliste
}

// The section's statics, tables and strings
AND cgdata() BE
{ LET p = dlist
  UNTIL p=0 DO
  { UNLESS h2!p=0 DO { wrlab(h2!p); writes(":*n") }
    writef("        WORD 0x%x8*n", h3!p)
    p := !p
  }
  dlist, dliste := 0, @dlist
}

// GLOBAL n (g l)*: the end of the section. The data, then the global initialisation as
// comments that sial2opc.py -a puts in the global vector.
AND cgglobal(n) BE
{ incode := FALSE
  cgdata()
  FOR i = 1 TO n DO
  { LET g = rdgn()
    LET l = rdl()
    writef("## GLOBAL %n ", g); wrlab(l); newline()
  }
}

AND setlab(l) BE
{ wrlab(l)
  writes(":*n")
  labv!l := 1
}

// ------------------------------------------------------------------
// Register slaving (as in bcplcgarmv7.b)
// ------------------------------------------------------------------

AND class(a) = VALOF
{ LET k, n = h1!a, h2!a
  LET bits = regscontaining(k, n)
  SWITCHON k INTO
  { DEFAULT:                         ENDCASE
    CASE k_glob: CASE k_loc: CASE k_lab:
      bits := bits | c_m;            ENDCASE
    CASE k_numb:
      bits := bits | c_w;            ENDCASE
    CASE k_reg:
      bits := bits | c_r | c_cr
  }
  RESULTIS bits
}

AND initslave() BE FOR r = 0 TO 15 DO slave!r := 0

AND forgetr(r) BE IF rlo<=r<=rhi UNLESS slave!r=0 DO
{ LET a = @slave!r
  UNTIL !a=0 DO a := !a
  !a := freelist
  freelist := slave!r
  slave!r := 0
}

AND forgetall() BE FOR r = rlo TO rhi DO forgetr(r)

AND remem(r, k, n) BE IF rlo<=r<=rhi & k<k_reg UNLESS k=k_loc & vregof(n)>0 DO
  slave!r := getblk(slave!r, k, n)

AND moveinfo(s, r) BE UNLESS s=r DO
{ LET p = slave!s
  forgetr(r)
  UNTIL p=0 DO
  { remem(r, h2!p, h3!p)
    p := !p
  }
}

// Forget the slave information about the variable (k, n)
AND forgetvar(k, n) BE FOR r = rlo TO rhi DO
{ LET a = @slave!r
  { LET p = !a
    IF p=0 BREAK
    TEST h3!p=n & h2!p=k
    THEN { !a := !p
           freeblk(p)
         }
    ELSE a := p
  } REPEAT
}

// After a store through a pointer: forget every global and static, and the locals a pointer
// could reach (from the lowest whose address the function takes, minllp, up), keeping
// constants and addresses
AND forgetallvars() BE FOR r = rlo TO rhi DO
{ LET a = @slave!r
  { LET p = !a
    IF p=0 BREAK
    TEST h2!p=k_glob | h2!p=k_lab | h2!p=k_loc & h3!p>=minllp
    THEN { !a := !p
           freeblk(p)
         }
    ELSE a := p
  } REPEAT
}

AND regscontaining(k, n) = VALOF
{ LET regset = 0
  IF k=k_reg RESULTIS 1<<n | c_cr | c_r
  FOR r = rlo TO rhi IF isinslave(r, k, n) DO regset := regset | 1<<r | c_cr
  RESULTIS regset
}

AND isinslave(r, k, n) = VALOF
{ LET p = slave!r
  UNTIL p=0 DO
  { IF h2!p=k & h3!p=n RESULTIS TRUE
    p := !p
  }
  RESULTIS FALSE
}

AND regsinuse() = VALOF
{ LET regset = 0
  FOR t = tempv TO arg1 BY 3 IF h1!t=k_reg DO regset := regset | 1<<h2!t
  RESULTIS regset
}

AND regswithinfo() = VALOF
{ LET regset = 0
  FOR r = rlo TO rhi UNLESS slave!r=0 DO regset := regset | 1<<r
  RESULTIS regset
}

AND getblk(a, b, c) = VALOF
{ LET p = freelist
  TEST p=0
  THEN { dp := dp-blkupb-1
         IF dp<=wsfloor DO
         { cgerror("Program too large - increase workspace")
           longjump(fin_p, fin_l)
         }
         p := dp
       }
  ELSE freelist := !p
  h1!p, h2!p, h3!p := a, b, c
  RESULTIS p
}

AND freeblk(p) BE
{ !p := freelist
  freelist := p
}

// ------------------------------------------------------------------
// Debugging output (as comments in the assembler)
// ------------------------------------------------------------------

AND dboutput() BE
{ IF debug>=14 DO
  { writes("## REGS:")
    FOR r = rlo TO rhi DO
    { LET p = slave!r
      IF p=0 LOOP
      writef(" r%n=", r)
      WHILE p DO
      { wrkn(h2!p, h3!p)
        writes(" ")
        p := !p
      }
    }
    newline()
  }
  IF debug>=13 DO
  { writef("## SS ssp=%n:", ssp)
    FOR p = tempv TO arg1 BY 3 DO
    { writes(" ")
      wrkn(h1!p, h2!p)
    }
    newline()
  }
}

AND wrkn(k, n) BE
{ LET s = VALOF SWITCHON k INTO
  { DEFAULT:       RESULTIS "?"
    CASE k_numb:   RESULTIS "N"
    CASE k_fnlab:  RESULTIS "F"
    CASE k_lvloc:  RESULTIS "@P"
    CASE k_lvglob: RESULTIS "@G"
    CASE k_lvlab:  RESULTIS "@L"
    CASE k_loc:    RESULTIS "P"
    CASE k_glob:   RESULTIS "G"
    CASE k_lab:    RESULTIS "L"
    CASE k_reg:    RESULTIS "R"
  }
  writef("%s%n", s, n)
}
