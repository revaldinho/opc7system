// heap.b - getvec and freevec for programs using the system's library (04/12/2026): a first-fit
// allocator in place of BLIB's, which only moved the syslib's heap pointer down (Sys_getvec), gave
// nothing back (Sys_freevec) and never said when memory ran out. Linked after the library (sysrun.sh), so
// its getvec and freevec take their globals, and the library's own calls come here too.
//
//   getvec(upb)   a vector v!0 ... v!upb, or 0 if there is no room (or upb < 0)
//   freevec(v)    gives it back (0 is ignored); a vector not from getvec, or freed twice, aborts
//   maxvec()      the largest upb getvec would give now
//   heapfree()    the words free, in all
//
// The arena is taken at the first getvec: from the top the syslib's heap had (the program's heap start,
// sial2opc.py --heapstart) down to a quarter of the way from the BCPL frames' start (G + 0x1000, where
// the frames grow up from), leaving that quarter for them. Each block has a word before it: its size in
// words, that word included, negative while it is in use. The free blocks are a list in address order
// (next in their second word), so a block given back is merged with free neighbours.
SECTION "HEAP"
GET "libhdr"
GET "opc7sys"

STATIC { freel = 0; arenalo = 0; arenahi = 0 }

LET heapinit() BE
{ LET hi = sys(Sys_getvec, 0)                 // the old heap's top word
  LET fs = @globsize + #x1000                 // where the frames start
  LET lo = fs + (hi - fs) / 4
  sys(Sys_getvec, hi - lo - 1)                // the rest down to lo: the arena is lo ... hi
  arenalo, arenahi := lo, hi
  freel := lo
  lo!0, lo!1 := hi - lo + 1, 0
}

AND getvec(upb) = VALOF
{ LET need, prev, h = upb + 2, 0, 0
  IF upb < 0 RESULTIS 0
  UNLESS arenahi DO heapinit()
  h := freel
  WHILE h DO
  { LET s = h!0
    IF s >= need DO
    { TEST s - need >= 2
      THEN { h!0 := s - need; h := h + s - need }        // the top part: the list is unchanged
      ELSE { need := s; TEST prev THEN prev!1 := h!1 ELSE freel := h!1 }
      h!0 := -need
      RESULTIS h + 1
    }
    prev, h := h, h!1
  }
  RESULTIS 0
}

AND freevec(v) BE
{ LET h, s, prev, n = v - 1, 0, 0, freel
  IF v = 0 RETURN
  s := -h!0
  IF s < 2 | h < arenalo | h + s > arenahi + 1 DO
  { writef("freevec(%n): not a vector from getvec, or freed already*n", v)
    abort(999)
    RETURN
  }
  WHILE n & n < h DO prev, n := n, n!1
  TEST n & h + s = n THEN h!0, h!1 := s + n!0, n!1 ELSE h!0, h!1 := s, n
  TEST prev = 0 THEN freel := h
  ELSE TEST prev + prev!0 = h THEN prev!0, prev!1 := prev!0 + h!0, h!1
  ELSE prev!1 := h
}

AND maxvec() = VALOF
{ LET m, h = 0, freel
  UNLESS arenahi DO heapinit()
  WHILE h DO { IF h!0 > m DO m := h!0; h := h!1 }
  RESULTIS m - 2
}

AND heapfree() = VALOF
{ LET t, h = 0, freel
  UNLESS arenahi DO heapinit()
  WHILE h DO { t := t + h!0; h := h!1 }
  RESULTIS t
}
