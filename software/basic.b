// basic.b - OPC7 BASIC (05/12/2026, ../doc/basic.md): a BBC BASIC-like interpreter, written from scratch,
// run from the CLI. Phases 1-4: integers, strings, the program editor, control statements and errors;
// arrays and DATA; PROC and FN; files (SAVE, LOAD, CHAIN as plain text; OPENIN, OPENOUT, BGET#... ; *CAT).
//
// Programs are kept tokenised as on the BBC Micro (its token values): from PAGE, each line is its number
// (high byte, low byte), the line's length and its text, ended by 13; a high byte of #xFF ends the
// program. The text is packed, a byte a character (bext and bdep make that nearly as fast as a word
// a character: 05/12/2026). Addresses are byte addresses (a word address times 4), so 0%a is the byte at a.
// Variables are allocated upwards from LOMEM (above the program) and cleared when the program changes.
SECTION "BASIC"
GET "libhdr"
GET "opc7sys"
MANIFEST { why_notfound = 0; why_exists = 1; why_notempty = 2; why_badname = 3; why_denied = 4; why_full = 5 }  // plat_why's
GET "basicplat"
GET "edit"

MANIFEST {
  t_int = 1; t_real = 2; t_str = 3                  // a value's type (etype)
  k_int = 1; k_num = 2; k_str = 3                   // a variable's kind: A%, A, A$
  f_cond = 1; f_line = 2; f_rest = 4; f_name = 8    // keyword flags (the tokeniser's)
  maxfor = 32; maxrep = 32; maxsub = 64; maxwhile = 32   // control stack depths
  forsize = 11                                      // a FOR: var, kind, lim, step, place, line, real?, real lim, step
  signbit = #x80000000
  tmpwords = 8192                                   // the temporary strings' space, per statement
  hashsize = 64
  maxlibs = 8
  maxname = 40
  linewords = 300                                   // a tokenised line, a word each
  maxlocal = 512; localsize = 5                     // LOCAL's and the parameters' saved values
  maxargs = 16
  vcsize = 256                                      // varref's cache (a power of 2)
  icsize = 64                                       // doif's (where a false IF goes on)
  bcsize = 64                                       // blockskip's (where a WHILE, IF, CASE block goes on)
  lcsize = 64                                       // dogoto's (a line number's line)
  ncsize = 64                                       // number literals' (factor)
  pcsize = 64                                       // finddef's (a PROC or FN call's DEF)
  c_letter = 1; c_digit = 2; c_at = 4; c_alnum = 3; c_namestart = 5   // ctab's classes
  maxch = 8                                         // open files (channels 1 to maxch)
  ch_scb = 0; ch_write = 1; ch_ptr = 2; ch_ext = 3; ch_peek = 4; ch_eofrd = 5; ch_name = 6
  chsize = ch_name + 65

  tk_and = #x80; tk_div = #x81; tk_eor = #x82; tk_mod = #x83; tk_or = #x84; tk_error = #x85; tk_line = #x86
  tk_off = #x87; tk_step = #x88; tk_spc = #x89; tk_tab = #x8A; tk_else = #x8B; tk_then = #x8C
  tk_lineno = #x8D; tk_openin = #x8E; tk_ptr = #x8F; tk_page = #x90; tk_time = #x91; tk_lomem = #x92
  tk_himem = #x93; tk_abs = #x94; tk_acs = #x95; tk_adval = #x96; tk_asc = #x97; tk_asn = #x98
  tk_atn = #x99; tk_bget = #x9A; tk_cos = #x9B; tk_count = #x9C; tk_deg = #x9D; tk_erl = #x9E
  tk_err = #x9F; tk_eval = #xA0; tk_exp = #xA1; tk_ext = #xA2; tk_false = #xA3; tk_fn = #xA4
  tk_get = #xA5; tk_inkey = #xA6; tk_instr = #xA7; tk_int = #xA8; tk_len = #xA9; tk_ln = #xAA
  tk_log = #xAB; tk_not = #xAC; tk_openup = #xAD; tk_openout = #xAE; tk_pi = #xAF; tk_point = #xB0
  tk_pos = #xB1; tk_rad = #xB2; tk_rnd = #xB3; tk_sgn = #xB4; tk_sin = #xB5; tk_sqr = #xB6
  tk_tan = #xB7; tk_to = #xB8; tk_true = #xB9; tk_usr = #xBA; tk_val = #xBB; tk_vpos = #xBC
  tk_chrs = #xBD; tk_gets = #xBE; tk_inkeys = #xBF; tk_lefts = #xC0; tk_mids = #xC1; tk_rights = #xC2
  tk_strs = #xC3; tk_strings = #xC4; tk_eof = #xC5; tk_auto = #xC6; tk_delete = #xC7; tk_load = #xC8
  tk_list = #xC9; tk_new = #xCA; tk_old = #xCB; tk_renumber = #xCC; tk_save = #xCD
  tk_quit = #xCE                                    // (this BASIC's own)
  tk_bv = #xCF                                     // BASIC V's keywords: tk_bv then x_..., a byte from 1 (as kw: 256 + x)
  x_while = 1; x_endwhile = 2; x_case = 3; x_of = 4; x_when = 5; x_otherwise = 6; x_endcase = 7; x_endif = 8
  x_edit = 9; x_wait = 10; x_swap = 11; x_install = 12
  b_wend = 0; b_ifelse = 1; b_endif = 2; b_endcase = 3; b_when = 4   // blockskip's searches
  tk_sound = #xD4; tk_bput = #xD5; tk_call = #xD6; tk_chain = #xD7; tk_clear = #xD8; tk_close = #xD9
  tk_clg = #xDA; tk_cls = #xDB; tk_data = #xDC; tk_def = #xDD; tk_dim = #xDE; tk_draw = #xDF
  tk_end = #xE0; tk_endproc = #xE1; tk_envelope = #xE2; tk_for = #xE3; tk_gosub = #xE4; tk_goto = #xE5
  tk_gcol = #xE6; tk_if = #xE7; tk_input = #xE8; tk_let = #xE9; tk_local = #xEA; tk_mode = #xEB
  tk_move = #xEC; tk_next = #xED; tk_on = #xEE; tk_vdu = #xEF; tk_plot = #xF0; tk_print = #xF1
  tk_proc = #xF2; tk_read = #xF3; tk_rem = #xF4; tk_repeat = #xF5; tk_report = #xF6; tk_restore = #xF7
  tk_return = #xF8; tk_run = #xF9; tk_stop = #xFA; tk_colour = #xFB; tk_trace = #xFC; tk_until = #xFD
  tk_width = #xFE; tk_oscli = #xFF
}

STATIC {
  page = 0; top = 0; himem = 0; lomem = 0; vartop = 0     // page, top: bytes; himem, lomem, vartop: words
  memtop = 0                                               // the top of BASIC's memory (a word address)
  memstart = 0                                             // and its bottom
  ptr = 0; curline = 0; count = 0; prwidth = 0               // curline 0: the immediate line; width: WIDTH (0 none)
  pagemode = FALSE; prow = 0; pcol = 0                     // page mode (VDU 14): the rows since a key, the column
  errnum = 0; errline = 0; errmsg = 0; errbuf = 0
  errlev = 0; errlab = 0; endlab = 0; quitlab = 0
  onerrptr = 0; onerrline = 0
  forstk = 0; forsp = 0; repstk = 0; repsp = 0; substk = 0; subsp = 0; whilestk = 0; whilesp = 0; bcache = 0
  statics = 0; hasht = 0
  ibuf = 0; lbuf = 0; nbuf = 0
  capbuf = 0; edpre = FALSE; edhist = 0                               // EDIT: the line listed into capbuf, then edited
  kwname = 0; kwflag = 0; kwlist = 0; nkw = 0; kwlen = 0
  etype = 0; vkind = 0; isarr = FALSE
  tmpvec = 0; tmpbase = 0; tmptop = 0
  oldb0 = -1; oldb1 = 0; escount = 0; timeoff = 0; seed = 12345
  clkday = 61041; clksec = 0; clkcs = 0                    // TIME$: a day (MJD), a second and plat_time() then
  clkread = FALSE; clkrtc = TRUE; clkrd = 0               // the calendar clock: read yet, the time's source, plat_time() then
  wholeok = FALSE; wholearr = 0                            // a() = ... (doassign, element)
  escoff = FALSE                                           // *ESC OFF: Esc is a key (27), not an Escape
  ontptr = 0; ontline = 0; ontnext = 0; ontcs = 25; ontsub = -1   // ON TIME: its text, when, how often (cs), its GOSUB level
  stepmask = 255                                           // stepchk's: 15 with ON TIME (it looks at TIME more often)
  asmopt = 3; asmsoft = FALSE                              // the assembler's OPT; an undefined name is P% (pass 1)
  emptystr = 0
  dataline = 0; dataptr = 0                                // READ's place: its line, after its item
  calldepth = 0; localstk = 0; lsp = 0; fnval = 0; fntype = 0
  pbuf = 0; evbuf = 0
  ctab = 0                                                 // each character's class (c_...)
  vcache = 0                                               // varref's cache
  icache = 0                                               // doif's
  lcache = 0                                               // dogoto's
  ncache = 0                                               // factor's, for number literals
  pcache = 0                                               // finddef's
  optab = 0                                                // each operator's precedence (exprp)
  chans = 0                                                // the channels (maxch of chsize words)
  conin = 0; conout = 0                                    // the console's streams
  loadscb = 0; savescb = 0                                 // LOAD's, SAVE's file (closed by an error)
  startarg = 0                                             // BASIC name: the program to CHAIN first
  gw = 512; gh = 256                                       // graphics (phase 5): the mode's pixels
  gox = 0; goy = 0                                         // the origin (VDU 29), in BBC units
  gx = 0; gy = 0; gpx = 0; gpy = 0                         // the last point and the one before it
  fgcol = 1; fgact = 0; bgcol = 0; bgact = 0               // GCOL's colours and actions
  vduq = 0; vducode = 0; vduneed = 0; vdui = 0             // VDU: the code and its parameters so far
  vdu5 = FALSE                                             // VDU 5: text at the graphics cursor (VDU 4 ends it)
  nlibs = 0; libs = 0; libnames = 0; liblo = 0; libtop = 0 // INSTALL's libraries: their lines' places and names,
  installing = FALSE; instpage = 0; insttop = 0; libibuf = 0   // from liblo up to libtop (bytes), above HIMEM
  libcell = 0                                              // @lib$'s cells
  ncol = 2; hwinks = 2                                     // the mode's logical colours, the display's inks
  crtcbase = 0; crtcmod = 0; crtc12 = 0; crtc13 = 0        // VDU 23,0: the BBC's screen start, its registers
  hwreals = FALSE                                          // real arithmetic on the multiply/divide unit
  rm = 0; re = 0; rs = 0                                   // a real unpacked (phase 6): mantissa, exponent, sign
  dn = 0; dp = 0                                           // decimal's digits and exponent
  pend = 0; dh = 0; dl = 0; pn = 0; pg = 0               // parsenum: where the number ended; its digits
  sbuf = 0; slen = 0                                       // realstr's characters
}

// ---------------------------------------------------------------- the keyword table
LET kw(name, tok, flags) BE
{ kwname!tok, kwflag!tok := name, flags
  kwlist!nkw := tok
  nkw := nkw + 1
}

AND kwinit() BE
{ FOR i = 0 TO 255 + 16 DO kwname!i, kwflag!i := 0, 0
  kw("WHILE", 256 + x_while, 0); kw("ENDWHILE", 256 + x_endwhile, f_cond); kw("CASE", 256 + x_case, 0)
  kw("OF", 256 + x_of, f_cond); kw("WHEN", 256 + x_when, 0); kw("OTHERWISE", 256 + x_otherwise, f_cond)
  kw("ENDCASE", 256 + x_endcase, f_cond); kw("ENDIF", 256 + x_endif, f_cond); kw("EDIT", 256 + x_edit, 0)
  kw("WAIT", 256 + x_wait, f_cond); kw("SWAP", 256 + x_swap, f_cond); kw("INSTALL", 256 + x_install, 0)
  kw("AND", tk_and, 0); kw("ABS", tk_abs, 0); kw("ACS", tk_acs, 0); kw("ADVAL", tk_adval, 0)
  kw("ASC", tk_asc, 0); kw("ASN", tk_asn, 0); kw("ATN", tk_atn, 0); kw("AUTO", tk_auto, 0)
  kw("BGET", tk_bget, f_cond); kw("BPUT", tk_bput, f_cond); kw("COLOUR", tk_colour, 0)
  kw("CALL", tk_call, 0); kw("CHAIN", tk_chain, 0); kw("CHR$", tk_chrs, 0); kw("CLEAR", tk_clear, f_cond)
  kw("CLOSE", tk_close, f_cond); kw("CLG", tk_clg, f_cond); kw("CLS", tk_cls, f_cond); kw("COS", tk_cos, 0)
  kw("COUNT", tk_count, f_cond); kw("DATA", tk_data, f_rest); kw("DEG", tk_deg, 0); kw("DEF", tk_def, 0)
  kw("DELETE", tk_delete, 0); kw("DIV", tk_div, 0); kw("DIM", tk_dim, 0); kw("DRAW", tk_draw, 0)
  kw("ENDPROC", tk_endproc, f_cond); kw("END", tk_end, f_cond); kw("ENVELOPE", tk_envelope, 0)
  kw("ELSE", tk_else, f_line); kw("EVAL", tk_eval, 0); kw("ERL", tk_erl, f_cond); kw("ERROR", tk_error, 0)
  kw("EOF", tk_eof, f_cond); kw("EOR", tk_eor, 0); kw("ERR", tk_err, f_cond); kw("EXP", tk_exp, 0)
  kw("EXT", tk_ext, f_cond); kw("FOR", tk_for, 0); kw("FALSE", tk_false, f_cond); kw("FN", tk_fn, f_name)
  kw("GOTO", tk_goto, f_line); kw("GET$", tk_gets, 0); kw("GET", tk_get, 0); kw("GOSUB", tk_gosub, f_line)
  kw("GCOL", tk_gcol, 0); kw("HIMEM", tk_himem, f_cond); kw("INPUT", tk_input, 0); kw("IF", tk_if, 0)
  kw("INKEY$", tk_inkeys, 0); kw("INKEY", tk_inkey, 0); kw("INT", tk_int, 0); kw("INSTR(", tk_instr, 0)
  kw("LIST", tk_list, 0); kw("LINE", tk_line, 0); kw("LOAD", tk_load, 0); kw("LOMEM", tk_lomem, f_cond)
  kw("LOCAL", tk_local, 0); kw("LEFT$(", tk_lefts, 0); kw("LEN", tk_len, 0); kw("LET", tk_let, 0)
  kw("LOG", tk_log, 0); kw("LN", tk_ln, 0); kw("MID$(", tk_mids, 0); kw("MODE", tk_mode, 0)
  kw("MOD", tk_mod, 0); kw("MOVE", tk_move, 0); kw("NEXT", tk_next, 0); kw("NEW", tk_new, f_cond)
  kw("NOT", tk_not, 0); kw("OLD", tk_old, f_cond); kw("ON", tk_on, 0); kw("OFF", tk_off, 0)
  kw("OR", tk_or, 0); kw("OPENIN", tk_openin, 0); kw("OPENOUT", tk_openout, 0); kw("OPENUP", tk_openup, 0)
  kw("OSCLI", tk_oscli, 0); kw("PRINT", tk_print, 0); kw("PAGE", tk_page, f_cond); kw("PTR", tk_ptr, f_cond)
  kw("PI", tk_pi, f_cond); kw("PLOT", tk_plot, 0); kw("POINT(", tk_point, 0); kw("PROC", tk_proc, f_name)
  kw("POS", tk_pos, f_cond); kw("QUIT", tk_quit, f_cond); kw("RETURN", tk_return, f_cond)
  kw("REPEAT", tk_repeat, 0); kw("REPORT", tk_report, f_cond); kw("READ", tk_read, 0)
  kw("REM", tk_rem, f_rest); kw("RUN", tk_run, f_cond); kw("RAD", tk_rad, 0); kw("RESTORE", tk_restore, f_line)
  kw("RIGHT$(", tk_rights, 0); kw("RND", tk_rnd, f_cond); kw("RENUMBER", tk_renumber, 0)
  kw("STEP", tk_step, 0); kw("SAVE", tk_save, 0); kw("SGN", tk_sgn, 0); kw("SIN", tk_sin, 0)
  kw("SQR", tk_sqr, 0); kw("SPC", tk_spc, 0); kw("STR$", tk_strs, 0); kw("STRING$(", tk_strings, 0)
  kw("SOUND", tk_sound, 0); kw("STOP", tk_stop, f_cond); kw("TAN", tk_tan, 0); kw("THEN", tk_then, f_line)
  kw("TO", tk_to, 0); kw("TAB(", tk_tab, 0); kw("TRACE", tk_trace, 0); kw("TIME", tk_time, f_cond)
  kw("TRUE", tk_true, f_cond); kw("UNTIL", tk_until, 0); kw("USR", tk_usr, 0); kw("VDU", tk_vdu, 0)
  kw("VAL", tk_val, 0); kw("VPOS", tk_vpos, f_cond); kw("WIDTH", tk_width, 0)
}

// ---------------------------------------------------------------- characters and output
AND isletter(c) = (c & -256) = 0 & (ctab!c & c_letter) ~= 0
AND isdigit(c) = '0' <= c <= '9'
AND isalnum(c) = (c & -256) = 0 & (ctab!c & c_alnum) ~= 0
AND ctinit() BE
{ ctab := getvec(255)
  FOR c = 0 TO 255 DO
    ctab!c := ('A' <= c <= 'Z' | 'a' <= c <= 'z' | c = '_' | c = '`' -> c_letter, 0) |
              ('0' <= c <= '9' -> c_digit, 0) | (c = '@' -> c_at, 0)
  optab := getvec(255)
  FOR c = 0 TO 255 DO optab!c := 0
  optab!tk_or, optab!tk_eor, optab!tk_and := 1, 1, 2
  optab!'=', optab!'<', optab!'>' := 3, 3, 3
  optab!'+', optab!'-' := 4, 4
  optab!'**', optab!'/', optab!tk_div, optab!tk_mod := 5, 5, 5, 5
  optab!'^' := 6
}
AND hexval(c) = '0' <= c <= '9' -> c - '0', 'A' <= c <= 'F' -> c - 'A' + 10, -1

AND out(c) BE
{ IF capbuf DO                                           // EDIT's listing: into capbuf, not shown
  { IF c ~= '*n' & capbuf%0 < 255 DO { capbuf%0 := capbuf%0 + 1; capbuf%(capbuf%0) := c }
    RETURN
  }
  IF savescb = 0 & vduneed = 0 & (c = 4 | c = 5) DO { vdu5 := c = 5; RETURN }   // (PRINT CHR$5 too)
  IF savescb = 0 & (vduneed > 0 | (c < 32 & vdulen(c) > 0)) DO   // a control code with parameters, and
  { count := count + 1                                 // those: VDU's (16/12/2026), as on the BBC Micro
    vdu(c)
    RETURN
  }
  IF vdu5 & savescb = 0 DO                             // VDU 5: drawn at the graphics cursor
  { gchar(c)
    TEST c = '*n' THEN count := 0 ELSE count := count + 1
    RETURN
  }
  IF prwidth > 0 & c ~= '*n' & count >= prwidth DO { scrch('*n'); count := 0 }   // WIDTH, as on the BBC Micro
  scrch(c)
  TEST c = '*n' THEN count := 0 ELSE count := count + 1
}

// c to the screen. Page mode (13/12/2026, as the BBC Micro's: VDU 14 on, VDU 15 off, or Ctrl-O at the
// prompt): after a screenful of rows (less one) since the keyboard was last read, wait for a key (Esc an
// Escape error). Rows, not lines: a long line wraps onto more, as the ROM wraps it (the cursor waits at
// a full row's end, and the next character, not a newline, starts a new row)
AND scrch(c) BE
{ TEST c >= 32 THEN
  { IF pcol >= (gw >> 3) DO { pagerow(); pcol := 0 }    // (8-pixel characters)
    pcol := pcol + 1
  }
  ELSE SWITCHON c INTO
  { CASE '*n': pagerow(); pcol := 0; ENDCASE
    CASE '*c': pcol := 0; ENDCASE
    CASE 8:  IF pcol > 0 DO pcol := pcol - 1; ENDCASE
    CASE 9:  IF pcol < (gw >> 3) DO pcol := (pcol | 7) + 1; ENDCASE
    CASE 12: prow, pcol := 0, 0; ENDCASE
    CASE 14: pagemode, prow := TRUE, 0; ENDCASE
    CASE 15: pagemode := FALSE; ENDCASE
  }
  wrch(c)
}
AND pagerow() BE                                       // a new row about to start
{ IF pagemode & prow >= (gh >> 3) - 1 DO key(rdch())  // (key: Esc an error, prow reset)
  prow := prow + 1
}
AND edkey(ch) BE IF ch = 15 DO pagemode, prow := ~pagemode, 0   // Ctrl-O while a line is typed

AND outs(s) BE FOR i = 1 TO s%0 DO out(s%i)

// CALL or USR at &FF00-&FFFF: a BBC Micro program calling the MOS (CALL &FFF1, OSWORD), which isn't
// here; named, and &FF00-&FFFF refused, rather than run as words of RAM (09/12/2026)
AND mosentry(a) BE SWITCHON a INTO
{ DEFAULT:    error(0, "Bad address")
  CASE #xFFB9: error(0, "OSRDRM not supported")
  CASE #xFFBC: error(0, "VDUCHR not supported")
  CASE #xFFBF: error(0, "OSEVEN not supported")
  CASE #xFFC2: error(0, "GSINIT not supported")
  CASE #xFFC5: error(0, "GSREAD not supported")
  CASE #xFFC8: error(0, "NVRDCH not supported")
  CASE #xFFCB: error(0, "NVWRCH not supported")
  CASE #xFFCE: error(0, "OSFIND not supported")
  CASE #xFFD1: error(0, "OSGBPB not supported")
  CASE #xFFD4: error(0, "OSBPUT not supported")
  CASE #xFFD7: error(0, "OSBGET not supported")
  CASE #xFFDA: error(0, "OSARGS not supported")
  CASE #xFFDD: error(0, "OSFILE not supported")
  CASE #xFFE0: error(0, "OSRDCH not supported")
  CASE #xFFE3: error(0, "OSASCI not supported")
  CASE #xFFE7: error(0, "OSNEWL not supported")
  CASE #xFFEE: error(0, "OSWRCH not supported")
  CASE #xFFF1: error(0, "OSWORD not supported")
  CASE #xFFF4: error(0, "OSBYTE not supported")
  CASE #xFFF7: error(0, "OSCLI not supported")
}

// CALL and USR: machine code at word address a (09/12/2026: as P% and labels are; it was a byte address),
// given A% to G% in r1 to r7 (08/12/2026; as BBC BASIC for ARM gives A% to H% in R0 to R7: OPC7's r0 is 0).
// a must be below the top of BASIC's memory (the ROM's and the programs' words, BASIC's, its memory up to
// and past HIMEM), which catches most byte addresses given by mistake. The static variables A%-G% are
// statics!1 to statics!7, so plat_call gets them as a vector
AND mcall(a) = VALOF
{ IF #xFF00 <= a <= #xFFFF DO mosentry(a)
  UNLESS 0 <= a < memtop DO error(0, "Bad address")
  RESULTIS plat_call(a, statics + ('A' - '@'))
}

AND newl() BE out('*n')

// n in decimal (or hex) as a temporary string
AND numstr(n, hex) = VALOF
{ LET s = newtmp(4)
  LET d = VEC 12
  LET k, neg, u = 0, FALSE, n
  TEST hex THEN
  { { d!k := u & 15; u := u >> 4; k := k + 1 } REPEATUNTIL u = 0 }
  ELSE
  { IF n < 0 DO neg := TRUE
    { LET r = u MOD 10               // the sign of u: digits from the negative side, for minint
      d!k := r < 0 -> -r, r
      u := u / 10
      k := k + 1
    } REPEATUNTIL u = 0
  }
  s%0 := 0
  IF neg DO { s%0 := 1; s%1 := '-' }
  FOR i = k - 1 TO 0 BY -1 DO { s%0 := s%0 + 1; s%(s%0) := (d!i < 10 -> '0' + d!i, 'A' + d!i - 10) }
  RESULTIS s
}

AND width() = statics!0 & 255                          // @%'s field width

// ---------------------------------------------------------------- errors
AND error(n, msg) BE
{ errnum, errmsg := n, msg
  errline := curline = 0 -> 0, lineno(curline)
  longjump(errlev, errlab)
}

// Escape while running: as the BBC Micro acknowledges it, the keys waiting are dropped, the Esc's own 27 among
// them, which would otherwise be read at the prompt as a second Escape (22/12/2026)
AND escchk() BE
{ escount := escount + 1
  IF (escount & 255) = 0 & plat_escape() & ~escoff DO { plat_flushkeys(); error(17, "Escape") }
}

// the same between statements (the next line, GOTO, NEXT, UNTIL), where ON TIME's statements may run too
// (30/12/2026, as Russell's BASICs): as a GOSUB, until their RETURN; not again until then
AND stepchk() BE
{ escount := escount + 1
  IF (escount & stepmask) = 0 DO
  { IF (escount & 255) = 0 & plat_escape() & ~escoff DO { plat_flushkeys(); error(17, "Escape") }
    IF ontptr & ontsub < 0 & plat_time() - ontnext >= 0 DO
    { ontnext := plat_time() + ontcs
      ontsub := subsp
      pushsub()
      ptr, curline := ontptr, ontline
    }
  }
}

// ---------------------------------------------------------------- temporary strings
AND newtmp(words) = VALOF
{ LET s = tmptop
  tmptop := tmptop + words
  IF tmptop > tmpvec + tmpwords DO { tmptop := tmpbase; error(0, "No room") }
  RESULTIS s
}

AND tmpstr(len) = VALOF
{ LET s = newtmp(len / 4 + 1)
  s%0 := len
  RESULTIS s
}

// ---------------------------------------------------------------- the program
AND lineno(l) = (0%l << 8) | 0%(l + 1)
AND linelen(l) = 0%(l + 2)
AND atend(l) = 0%l = #xFF

AND findline(n) = VALOF                                // the first line numbered n or more (or the end)
{ LET l = page
  UNTIL atend(l) | lineno(l) >= n DO l := l + linelen(l)
  RESULTIS l
}

AND moveup(from, to, n) BE FOR i = n - 1 TO 0 BY -1 DO 0%(to + i) := 0%(from + i)
AND movedown(from, to, n) BE FOR i = 0 TO n - 1 DO 0%(to + i) := 0%(from + i)

// put line n's text (tokens at byte address tb, len bytes; none: delete the line)
AND insertline(n, tb, len) BE
{ LET l = findline(n)
  IF ~atend(l) & lineno(l) = n DO
  { LET k = linelen(l)
    movedown(l + k, l, top - l - k)
    top := top - k
  }
  IF len > 0 DO
  { LET k = len + 4
    IF top + k + 256 > himem * 4 DO error(0, "No room")
    moveup(l, l + k, top - l)
    top := top + k
    0%l, 0%(l + 1), 0%(l + 2) := n >> 8, n & 255, k
    movedown(tb, l + 3, len)
    0%(l + k - 1) := 13
  }
  clearvars()
}

AND donew() BE
{ IF installing DO { 0%page, 0%(page + 1) := #xFF, #xFF; top := page + 2; RETURN }
  IF liblo DO                                          // the libraries go with the program
  { IF himem * 4 = liblo DO himem := libtop / 4
    nlibs, liblo, libtop := 0, 0, 0
  }
  oldb0, oldb1 := 0%page, 0%(page + 1)
  0%page, 0%(page + 1) := #xFF, #xFF
  top := page + 2
  clearvars()
}

// PAGE=n (11/12/2026): where the program is, as the BBC's: the one at n if there is one there, else an
// empty one; the program that was at PAGE stays where it is (PAGE set back finds it), and the variables
// stay. n is rounded down to a word (the BBC rounds to 256 bytes), and must be in BASIC's memory
AND setpage(n) BE
{ LET l = 0
  n := n & -4
  UNLESS memstart * 4 <= n & n + 256 <= himem * 4 DO error(0, "Bad PAGE")
  page, l := n, n
  UNTIL atend(l) DO
  { LET k = linelen(l)
    IF k < 4 | 0%l > #x7F | l + k > himem * 4 - 2 | 0%(l + k - 1) ~= 13 DO
    { 0%page, 0%(page + 1) := #xFF, #xFF                // not a program: an empty one
      l := page
      BREAK
    }
    l := l + linelen(l)
  }
  top := l + 2
}

AND doold() BE
{ LET l = page
  IF oldb0 < 0 | oldb0 = #xFF RETURN
  0%page, 0%(page + 1) := oldb0, oldb1
  UNTIL atend(l) DO
  { IF linelen(l) < 4 | l + linelen(l) > himem * 4 DO { donew(); error(0, "Bad program") }
    l := l + linelen(l)
  }
  top := l + 2
  oldb0 := -1
  clearvars()
}

// the line number token's 3 bytes (BBC BASIC's encoding)
AND putlineno(b, n) BE
{ LET lo, hi = n & 255, n >> 8
  0%b := (((lo & #xC0) >> 2) | ((hi & #xC0) >> 4)) NEQV #x54
  0%(b + 1) := (lo & #x3F) | #x40
  0%(b + 2) := (hi & #x3F) | #x40
}

AND getlineno(b) = VALOF
{ LET x = 0%b NEQV #x54
  LET lo = ((x << 2) & #xC0) | (0%(b + 1) & #x3F)
  LET hi = ((x << 4) & #xC0) | (0%(b + 2) & #x3F)
  RESULTIS (hi << 8) | lo
}

// ---------------------------------------------------------------- the tokeniser
// the keyword at s%i, or 0; kwlen its length in s
AND matchkw(s, i) = VALOF
{ LET n = s%0
  LET best, bestlen = 0, 0
  FOR k = 0 TO nkw - 1 DO
  { LET t = kwlist!k
    LET w = kwname!t
    LET m = w%0
    IF m > bestlen & i + m - 1 <= n DO
    { LET ok = TRUE
      FOR j = 1 TO m UNLESS s%(i + j - 1) = w%j DO { ok := FALSE; BREAK }
      IF ok & (kwflag!t & f_cond) ~= 0 & i + m <= n DO IF isalnum(s%(i + m)) DO ok := FALSE
      IF ok DO best, bestlen := t, m
    }
  }
  IF best DO { kwlen := bestlen; RESULTIS best }
  { LET j = i                                         // an abbreviation: P. for PRINT
    WHILE j <= n & 'A' <= s%j <= 'Z' DO j := j + 1
    IF j > i & j <= n & s%j = '.' DO
      FOR k = 0 TO nkw - 1 DO
      { LET t = kwlist!k
        LET w = kwname!t
        IF w%0 > j - i DO
        { LET ok = TRUE
          FOR q = i TO j - 1 UNLESS s%q = w%(q - i + 1) DO { ok := FALSE; BREAK }
          IF ok DO { kwlen := j - i + 1; RESULTIS t }
        }
      }
  }
  RESULTIS 0
}

// s%i... tokenised to the bytes at ob: how many
AND tokenise(s, i, ob) = VALOF
{ LET n, o = s%0, 0
  LET linemode, start = FALSE, TRUE
  WHILE i <= n DO
  { LET c = s%i
    IF o > 240 DO error(0, "Line too long")
    TEST c = '"' THEN
    { 0%(ob + o) := c; o := o + 1; i := i + 1
      WHILE i <= n & s%i ~= '"' DO { 0%(ob + o) := s%i; o := o + 1; i := i + 1 }
      IF i <= n DO { 0%(ob + o) := '"'; o := o + 1; i := i + 1 }
      linemode, start := FALSE, FALSE
    }
    ELSE TEST linemode & isdigit(c) THEN
    { LET v, j = 0, i
      WHILE j <= n & isdigit(s%j) DO { IF v < 100000 DO v := v * 10 + s%j - '0'; j := j + 1 }
      TEST v <= 32767 THEN
      { 0%(ob + o) := tk_lineno; putlineno(ob + o + 1, v); o := o + 4; i := j }
      ELSE { WHILE i < j DO { 0%(ob + o) := s%i; o := o + 1; i := i + 1 } }
      start := FALSE
    }
    ELSE TEST c = '&' THEN
    { 0%(ob + o) := c; o := o + 1; i := i + 1
      WHILE i <= n & hexval(s%i) >= 0 DO { 0%(ob + o) := s%i; o := o + 1; i := i + 1 }
      linemode, start := FALSE, FALSE
    }
    ELSE TEST c = '**' & start THEN                    // a star command: the rest as it is
    { WHILE i <= n DO { 0%(ob + o) := s%i; o := o + 1; i := i + 1 }
    }
    ELSE TEST isletter(c) THEN
    { LET t = 'A' <= c <= 'Z' -> matchkw(s, i), 0
      TEST t THEN
      { TEST t > 255 THEN { 0%(ob + o) := tk_bv; 0%(ob + o + 1) := t - 256; o := o + 2 }
        ELSE { 0%(ob + o) := t; o := o + 1 }
        i := i + kwlen
        linemode := (kwflag!t & f_line) ~= 0
        start := t = tk_then | t = tk_else
        IF (kwflag!t & f_rest) ~= 0 DO
          WHILE i <= n DO { 0%(ob + o) := s%i; o := o + 1; i := i + 1 }
        IF (kwflag!t & f_name) ~= 0 DO
          WHILE i <= n & isalnum(s%i) DO { 0%(ob + o) := s%i; o := o + 1; i := i + 1 }
      }
      ELSE
      { WHILE i <= n & isalnum(s%i) DO { 0%(ob + o) := s%i; o := o + 1; i := i + 1 }
        linemode, start := FALSE, FALSE
      }
    }
    ELSE
    { 0%(ob + o) := c; o := o + 1; i := i + 1
      UNLESS c = ' ' | c = ',' DO linemode := FALSE
      UNLESS c = ' ' DO start := c = ':'
    }
  }
  IF o > 250 DO error(0, "Line too long")
  RESULTIS o
}

// ---------------------------------------------------------------- listing
AND outnum5(n) BE
{ LET s = numstr(n, FALSE)
  FOR i = s%0 + 1 TO 5 DO out(' ')
  outs(s)
}

AND listline(l, pad) BE                               // (not padded: SAVE's)
{ LET p, q = l + 3, FALSE
  TEST pad THEN outnum5(lineno(l)) ELSE outs(numstr(lineno(l), FALSE))
  { LET c = 0%p
    IF c = 13 BREAK
    p := p + 1
    TEST q | c < #x80 THEN
    { out(c); IF c = '"' DO q := ~q }
    ELSE TEST c = tk_lineno THEN
    { outs(numstr(getlineno(p), FALSE)); p := p + 3 }
    ELSE TEST c = tk_bv THEN
    { outs(kwname!(256 + 0%p)); p := p + 1 }
    ELSE
    { TEST kwname!c THEN outs(kwname!c) ELSE out('?')
      IF c = tk_rem | c = tk_data DO
        UNTIL 0%p = 13 DO { out(0%p); p := p + 1 }
    }
  } REPEAT
  newl()
}

// ---------------------------------------------------------------- the text being run
AND skipsp() BE WHILE 0%ptr = ' ' DO ptr := ptr + 1
AND nextc() = VALOF
{ LET p = ptr
  WHILE 0%p = ' ' DO p := p + 1
  ptr := p
  RESULTIS 0%p
}
AND endofstmt(c) = c = ':' | c = 13 | c = tk_else

AND expect(c, n, msg) BE
{ UNLESS nextc() = c DO error(n, msg)
  ptr := ptr + 1
}

AND toeol() BE UNTIL 0%ptr = 13 DO ptr := ptr + 1

// a plain decimal number at ptr (LIST's, AUTO's...), or -1 if there is none
AND readnum() = VALOF
{ LET v = 0
  UNLESS isdigit(nextc()) RESULTIS -1
  WHILE isdigit(0%ptr) DO { IF v < 100000 DO v := v * 10 + 0%ptr - '0'; ptr := ptr + 1 }
  RESULTIS v
}

// ---------------------------------------------------------------- variables
AND clearvars() BE
{ IF installing RETURN                                 // (a library being made: the program's are kept)
  FOR i = 0 TO hashsize - 1 DO hasht!i := 0
  FOR i = 0 TO vcsize - 1 DO vcache!(i * 4) := 0
  FOR i = 0 TO icsize - 1 DO icache!(i * 2) := 0
  FOR i = 0 TO bcsize - 1 DO bcache!(i * 3) := 0
  FOR i = 0 TO lcsize - 1 DO lcache!(i * 2) := -1
  FOR i = 0 TO ncsize - 1 DO ncache!(i * 5) := 0
  FOR i = 0 TO pcsize - 1 DO pcache!(i * 3) := 0
  lomem := (top + 3) / 4 + 1
  vartop := lomem
  forsp, repsp, subsp, whilesp := 0, 0, 0, 0
  dataline, dataptr := 0, 0
}

AND varalloc(n) = VALOF
{ LET v = vartop
  vartop := vartop + n
  IF vartop >= himem DO { vartop := v; error(0, "No room") }
  RESULTIS v
}

AND isnamestart(c) = (c & -256) = 0 & (ctab!c & c_namestart) ~= 0

// Names (nbuf, pbuf and the variables' entries) are a word each: the length, then the characters.

// the name at ptr into nbuf: its kind (k_int, k_num, k_str), or 0 if there is none. An array's name
// ends with its ( (taken), and isarr is set.
AND getname() = VALOF
{ LET n, c, kind, p = 0, nextc(), k_num, ptr
  isarr := FALSE
  UNLESS (c & -256) = 0 & (ctab!c & c_namestart) ~= 0 RESULTIS 0
  IF c = '@' DO { n := 1; nbuf!1 := c; p := p + 1 }
  c := 0%p
  WHILE (ctab!c & c_alnum) ~= 0 DO                     // (program text is all below 256)
  { IF n < maxname DO { n := n + 1; nbuf!n := c }
    p := p + 1
    c := 0%p
  }
  IF c = '%' | c = '$' DO
  { n := n + 1; nbuf!n := c; p := p + 1
    kind := c = '%' -> k_int, k_str
  }
  IF n = 1 & nbuf!1 = '@' DO error(16, "Syntax error")
  IF 0%p = '(' DO { n := n + 1; nbuf!n := '('; p := p + 1; isarr := TRUE }
  nbuf!0 := n
  ptr := p
  RESULTIS kind
}

// the entry of the name in s: next, kind, three value words, the name. 0 if there is none (create FALSE)
AND findentry(s, kind, create) = VALOF
{ LET n = s!0
  LET h = n
  LET e = 0
  FOR i = 1 TO n DO h := h * 31 + s!i
  h := h & (hashsize - 1)
  e := hasht!h
  WHILE e DO
  { LET a = e + 5
    IF a!0 = n DO
    { LET i = n
      WHILE i > 0 & a!i = s!i DO i := i - 1
      IF i = 0 RESULTIS e
    }
    e := e!0
  }
  UNLESS create RESULTIS 0
  e := varalloc(5 + n + 1)
  e!0, e!1, e!2, e!3, e!4 := hasht!h, kind, 0, 0, 0
  IF kind = k_num & s!n ~= '(' DO e!2 := t_int
  FOR i = 0 TO n DO e!(5 + i) := s!i
  hasht!h := e
  RESULTIS e
}

// the value cells of the variable named in nbuf (of kind vkind): a word for A%; the type and the value
// for A; the string and its room in words for A$. 0 if there is no such variable and create is FALSE.
AND findvar(create) = VALOF
{ LET e = 0
  IF nbuf!0 = 2 & nbuf!2 = '%' & ('A' <= nbuf!1 <= 'Z' | nbuf!1 = '@') RESULTIS statics + nbuf!1 - '@'
  IF nbuf!0 = 5 & nbuf!1 = '@' & nbuf!2 = 'l' & nbuf!3 = 'i' & nbuf!4 = 'b' & nbuf!5 = '$' RESULTIS libcell
  e := findentry(nbuf, vkind, create)
  RESULTIS e -> e + 2, 0
}

AND cellsize(kind) = kind = k_int -> 1, kind = k_num -> 3, 2

// the variable or array element named at ptr: its cells (vkind its kind), or 0 if there is no such
// variable and create is FALSE. An array's subscripts are read here: its block is the number of
// dimensions, each one's size, then the elements.
// A name in the program is found once: vcache keeps, by the name's place in the text, the place after
// it, its kind (negated for an array) and its cells (an array's entry). Variables never move, so
// clearvars empties it; text outside the program (the immediate line, EVAL's) isn't kept.
AND varref(create) = VALOF
{ LET p, h, kind, e = ptr, 0, 0, 0
  WHILE 0%p = ' ' DO p := p + 1
  ptr := p
  IF (page <= p < top | liblo <= p < libtop) DO
  { h := vcache + (p & (vcsize - 1)) * 4
    IF h!0 = p DO
    { ptr, kind, e := h!1, h!2, h!3
      IF kind > 0 DO { vkind := kind; RESULTIS e }
      RESULTIS element(e, -kind)
    }
  }
  kind := getname()
  UNLESS kind DO error(16, "Syntax error")
  vkind := kind
  TEST isarr THEN
  { e := findentry(nbuf, kind, FALSE)
    UNLESS e & e!2 DO error(14, "Array")
    IF h DO h!0, h!1, h!2, h!3 := p, ptr, -kind, e
    RESULTIS element(e, kind)
  }
  ELSE
  { e := findvar(create)
    IF h & e DO h!0, h!1, h!2, h!3 := p, ptr, kind, e
    RESULTIS e
  }
}

// the element of array e (of kind kind) whose subscripts are at ptr (after the ( )
AND element(e, kind) = VALOF
{ LET b = e!2
  LET i, nd = 0, b!0
  IF wholeok & 0%ptr = ')' DO { ptr, wholearr, vkind := ptr + 1, e, kind; RESULTIS 0 }   // a() in doassign
  FOR d = 1 TO nd DO
  { LET s = intexpr()
    IF s < 0 | s >= b!d DO error(15, "Subscript")
    i := i * b!d + s
    TEST d < nd THEN comma() ELSE expect(')', 27, "Missing )")
  }
  vkind := kind
  RESULTIS b + 1 + nd + i * cellsize(kind)
}

AND varvalue(a, kind) = VALOF
{ SWITCHON kind INTO
  { CASE k_int: etype := t_int; RESULTIS !a
    CASE k_num: etype := a!0; RESULTIS etype = t_real -> a + 1, a!1
    CASE k_str: etype := t_str; RESULTIS (a!0 -> a!0, emptystr)
  }
  RESULTIS 0
}

AND store(a, kind, v) BE
{ SWITCHON kind INTO
  { CASE k_int: !a := intval(v); RETURN
    CASE k_num: IF etype = t_str DO error(6, "Type mismatch")
                TEST etype = t_real THEN a!0, a!1, a!2 := t_real, v!0, v!1 ELSE a!0, a!1 := etype, v
                RETURN
    CASE k_str: UNLESS etype = t_str DO error(6, "Type mismatch")
                { LET need = v%0 / 4 + 1
                  IF a!1 < need DO a!0, a!1 := varalloc(need + 2), need + 2
                  FOR i = 0 TO v%0 DO (a!0)%i := v%i
                }
                RETURN
  }
}

// ---------------------------------------------------------------- real numbers (phase 6, 06/12/2026)
// A real is two words: m, the mantissa (unsigned, its top bit set; 0 for zero), and x = (e + 1024) << 1
// | s, its exponent and sign: the value is (-1)^s * m * 2^(e - 32). That is BBC BASIC's precision (a
// 32-bit mantissa) with a wider range. An expression's real (etype t_real) is the address of such a
// pair: a temporary (newtmp, gone at the statement's end) or a variable's own cells. The arithmetic
// unpacks into rm, re, rs; mkreal packs them into a new temporary. With the multiply/divide unit (hwreals)
// radd, rmul, rdiv, rint and fsqr are the assembler of ../system/firmware/opc7sys_real.s instead, with the same
// results (21/12/2026); it is linked by this line, which sysrun.sh reads:
// sysrun-asm: opc7sys_real
AND ult(a, b) = (a NEQV signbit) < (b NEQV signbit)   // unsigned a < b
AND rex(r) = (r!1 >> 1) - 1024
AND rsg(r) = r!1 & 1

AND mkreal() = VALOF
{ LET r = newtmp(2)
  etype := t_real
  TEST rm = 0 | re < -1000 THEN r!0, r!1 := 0, 0
  ELSE
  { IF re > 1000 DO error(20, "Too big")
    r!0, r!1 := rm, (re + 1024) << 1 | rs
  }
  RESULTIS r
}

AND rk(m, e) = VALOF { rm, re, rs := m, e, 0; RESULTIS mkreal() }   // a constant
AND rint(n) = VALOF
{ UNLESS hwreals RESULTIS rintsw(n)
  { LET r = newtmp(2)
    etype := t_real
    realint(n, r)
    RESULTIS r
  }
}
AND rintsw(n) = VALOF                                   // (rnorm's work, without the low word)
{ LET e = 32
  rs := 0
  IF n = 0 DO { rm, re := 0, 0; RESULTIS mkreal() }
  IF n < 0 DO n, rs := -n, 1                           // (-minint is minint: 2^31 unsigned)
  IF (n >> 16) = 0 DO n, e := n << 16, e - 16
  IF (n >> 24) = 0 DO n, e := n << 8, e - 8
  IF (n >> 28) = 0 DO n, e := n << 4, e - 4
  IF (n >> 30) = 0 DO n, e := n << 2, e - 2
  IF n >= 0 DO n, e := n << 1, e - 1
  rm, re := n, e
  RESULTIS mkreal()
}
AND rv(v, t) = t = t_real -> v, rint(v)               // a number (of type t) as a real
AND iv(v, t) = t = t_real -> rtrunc(v), v             // and as an integer
AND rfactor() = VALOF                                  // a function's argument, as a real
{ LET v = factor()
  IF etype = t_str DO error(6, "Type mismatch")
  RESULTIS rv(v, etype)
}
AND rcopy(r) = VALOF { rm, re, rs := r!0, rex(r), rsg(r); RESULTIS mkreal() }
AND rneg(r) = VALOF { rm, re, rs := r!0, rex(r), 1 - rsg(r); RESULTIS mkreal() }
AND rabs(r) = VALOF { rm, re, rs := r!0, rex(r), 0; RESULTIS mkreal() }
AND rscale2(r, k) = VALOF { rm, re, rs := r!0, rex(r) + k, rsg(r); RESULTIS mkreal() }   // r * 2^k

// (hi + lo / 2^32) * 2^(e - 32), sign s, normalised and rounded (half up) into rm, re, rs
AND rnorm(hi, lo, e, s) BE
{ IF hi >= 0 DO                                        // (usually its top bit is set already)
  { IF hi = 0 DO
    { IF lo = 0 DO { rm, re, rs := 0, 0, 0; RETURN }
      hi, lo, e := lo, 0, e - 32
    }
    IF (hi >> 16) = 0 DO hi, lo, e := hi << 16 | lo >> 16, lo << 16, e - 16
    IF (hi >> 24) = 0 DO hi, lo, e := hi << 8 | lo >> 24, lo << 8, e - 8
    IF (hi >> 28) = 0 DO hi, lo, e := hi << 4 | lo >> 28, lo << 4, e - 4
    IF (hi >> 30) = 0 DO hi, lo, e := hi << 2 | lo >> 30, lo << 2, e - 2
    WHILE hi >= 0 DO hi, lo, e := hi << 1 | lo >> 31, lo << 1, e - 1
  }
  IF lo < 0 DO
  { hi := hi + 1
    IF hi = 0 DO hi, e := signbit, e + 1
  }
  rm, re, rs := hi, e, s
}

AND radd(a, b, neg) = VALOF
{ UNLESS hwreals RESULTIS raddsw(a, b, neg)
  { LET r = newtmp(2)
    etype := t_real
    IF realadd(a, b, r, neg) DO error(20, "Too big")
    RESULTIS r
  }
}
AND raddsw(a, b, neg) = VALOF                          // a + b, or a - b if neg is 1
{ LET ma, ea, sa = a!0, (a!1 >> 1) - 1024, a!1 & 1  // (rex and rsg, in place: this is the hot one)
  LET mb, eb, sb = b!0, (b!1 >> 1) - 1024, b!1 & 1 NEQV neg
  IF mb = 0 DO { rm, re, rs := ma, ea, sa; RESULTIS mkreal() }
  IF ma = 0 DO { rm, re, rs := mb, eb, sb; RESULTIS mkreal() }
  IF ea < eb | ea = eb & (ma NEQV signbit) < (mb NEQV signbit) DO   // a the larger
  { LET t = ma
    ma, mb := mb, t
    t := ea; ea, eb := eb, t
    t := sa; sa, sb := sb, t
  }
  { LET d, bh, bl = ea - eb, 0, 0
    TEST d = 0 THEN bh := mb
    ELSE TEST d < 32 THEN bh, bl := mb >> d, mb << (32 - d)
    ELSE IF d < 64 DO bl := mb >> (d - 32)
    TEST sa = sb THEN
    { LET h = ma + bh
      TEST (h NEQV signbit) < (ma NEQV signbit) THEN rnorm(h >> 1 | signbit, bl >> 1 | h << 31, ea + 1, sa)
      ELSE rnorm(h, bl, ea, sa)
    }
    ELSE rnorm(ma - bh - (bl ~= 0 -> 1, 0), -bl, ea, sa)
  }
  RESULTIS mkreal()
}

AND rmul(a, b) = VALOF
{ UNLESS hwreals RESULTIS rmulsw(a, b)
  { LET r = newtmp(2)
    etype := t_real
    IF realmul(a, b, r) DO error(20, "Too big")
    RESULTIS r
  }
}
AND rmulsw(a, b) = VALOF
{ LET ma, mb = a!0, b!0
  IF ma = 0 | mb = 0 DO { rm := 0; RESULTIS mkreal() }
  { LET a1, a0, b1, b0 = ma >> 16, ma & #xFFFF, mb >> 16, mb & #xFFFF
    LET p0, p1, p2, p3 = a0 * b0, a0 * b1, a1 * b0, a1 * b1
    LET mid = p1 + p2
    LET c1 = ult(mid, p1) -> #x10000, 0
    LET lo = p0 + (mid << 16)
    LET c2 = ult(lo, p0) -> 1, 0
    rnorm(p3 + (mid >> 16) + c1 + c2, lo, rex(a) + rex(b), rsg(a) NEQV rsg(b))
  }
  RESULTIS mkreal()
}

AND rdiv(a, b) = VALOF
{ UNLESS hwreals RESULTIS rdivsw(a, b)
  { LET r = newtmp(2)
    etype := t_real
    IF b!0 = 0 DO error(18, "Division by zero")
    IF realdiv(a, b, r) DO error(20, "Too big")
    RESULTIS r
  }
}
AND rdivsw(a, b) = VALOF          // ma * 2^33 / mb, 34 bits: a bit, then three 16-bit digits (Knuth's
{ LET ma, mb = a!0, b!0           // algorithm D: each digit estimated from mb's top half, then corrected
  LET top, hi, lo, r, b1, b0 = 0, 0, 0, ma, mb >> 16, mb & #xFFFF    // at most twice), shifted down by 15
  IF mb = 0 DO error(18, "Division by zero")
  IF ma = 0 DO { rm := 0; RESULTIS mkreal() }
  UNLESS ult(ma, mb) DO top, r := 1, ma - mb           // (then r < mb throughout)
  FOR k = 1 TO 3 DO
  { LET rh, rl = r >> 16, r << 16                      // r * 2^16, 48 bits
    LET q = ((r >> 1) / b1) << 1                       // r / b1 (unsigned)
    LET t0, t1, ph, pl = ?, ?, ?, ?
    IF r - q * b1 >= b1 DO q := q + 1
    IF q > #xFFFF DO q := #xFFFF
    t0, t1 := q * b0, q * b1                           // q * mb, 48 bits
    pl := t0 + (t1 << 16)
    ph := (t1 >> 16) + (ult(pl, t0) -> 1, 0)
    WHILE ph > rh | ph = rh & ult(rl, pl) DO
    { IF ult(pl, mb) DO ph := ph - 1
      pl, q := pl - mb, q - 1
    }
    r := rl - pl
    hi := hi << 16 | lo >> 16
    lo := lo << 16 | q
  }
  hi := hi | top << 16                                 // the 49-bit quotient: top, hi (16 bits), lo
  rnorm(hi >> 15, lo >> 15 | hi << 17, rex(a) - rex(b) + 31, rsg(a) NEQV rsg(b))
  RESULTIS mkreal()
}

AND rcmp(a, b) = VALOF                                 // <0, 0 or >0
{ LET ma, mb, sa, sb = a!0, b!0, a!1 & 1, b!1 & 1
  LET c = 0
  IF ma = 0 RESULTIS mb = 0 -> 0, sb -> 1, -1
  IF mb = 0 RESULTIS sa -> -1, 1
  UNLESS sa = sb RESULTIS sa -> -1, 1
  { LET ea, eb = a!1 >> 1, b!1 >> 1                    // (biased: compared alike)
    c := ea > eb -> 1, ea < eb -> -1, ma = mb -> 0, (ma NEQV signbit) < (mb NEQV signbit) -> -1, 1
  }
  RESULTIS sa -> -c, c
}

AND rfits(r) = VALOF                                   // an integer's range (or nearer 0)?
{ LET e = rex(r)
  IF r!0 = 0 | e <= 31 RESULTIS TRUE
  RESULTIS e = 32 & rsg(r) = 1 & r!0 = signbit
}
AND rtrunc(r) = VALOF                                  // towards 0 (BBC BASIC's A% = 2.7)
{ LET m, e = r!0, rex(r)
  LET v = 0
  IF m = 0 | e <= 0 RESULTIS 0
  UNLESS rfits(r) DO error(20, "Too big")
  v := m >> (32 - e)
  RESULTIS rsg(r) -> -v, v
}
AND rfloor(r) = VALOF                                  // INT
{ LET v, m, e = rtrunc(r), r!0, rex(r)
  IF rsg(r) & m ~= 0 & (e <= 0 | e < 32 & (m << e) ~= 0) DO v := v - 1
  RESULTIS v
}
AND rround(r) = rfloor(radd(r, rk(signbit, 0), 0))   // to the nearest integer

// ---- decimal: powers of ten, reading and writing
AND ipow10(k) = VALOF { LET p = 1; FOR i = 1 TO k DO p := p * 10; RESULTIS p }
AND rp10(k) = VALOF                                    // 10^k (k >= 0): 10^13 = 5^13 * 2^13 is exact
{ LET r = ?
  IF k <= 9 RESULTIS rint(ipow10(k))                   // (exact: as 1 * 10^k below)
  r := rint(1)
  WHILE k >= 13 DO { r := rmul(r, rscale2(rint(1220703125), 13)); k := k - 13 }
  IF k > 9 DO { r := rmul(r, rint(1000)); k := k - 3 }
  RESULTIS k = 0 -> r, rmul(r, rint(ipow10(k)))
}
AND rscale10(r, k) = VALOF                             // r * 10^k, in steps of at most 10^300
{ WHILE k > 300 DO r, k := rmul(r, rp10(300)), k - 300
  WHILE k < -300 DO r, k := rdiv(r, rp10(300)), k + 300
  RESULTIS k >= 0 -> rmul(r, rp10(k)), rdiv(r, rp10(-k))
}

// a number at s%i (i < lim; s 0 for the program's text, with ptr as i): an integer if it has no . or
// E and fits, else a real. Up to 18 significant digits are kept, in 64 bits (dh, dl), and rounded once
// into a real; then the power of ten. pend: where it ended.
// The digits are taken nine at a time into pn (pg of them), then folded into dh:dl (23/12/2026; one at a time
// into 64 bits before). At most 18 significant digits are kept, so dh:dl stays below 10^18
AND pdig(d) BE
{ pn, pg := pn * 10 + d, pg + 1
  IF pg = 9 DO pfold()
}
AND pfold() BE                                         // dh:dl := dh:dl * 10^pg + pn
{ LET m = ipow10(pg)
  TEST dh = 0 & dl = 0 THEN dl := pn
  ELSE
  { LET a1, a0, m1, m0 = dl >> 16, dl & #xFFFF, m >> 16, m & #xFFFF
    LET p0, p1, p2 = a0 * m0, a0 * m1, a1 * m0
    LET mid = p1 + p2
    LET c1 = ult(mid, p1) -> #x10000, 0
    LET lo = p0 + (mid << 16)
    LET c2 = ult(lo, p0) -> 1, 0
    dh := dh * m + a1 * m1 + (mid >> 16) + c1 + c2
    dl := lo + pn
    IF ult(dl, lo) DO dh := dh + 1
  }
  pn, pg := 0, 0
}
AND parsenum(s, i, lim) = VALOF
{ LET nd, k, real, j, n = 0, 0, FALSE, i, 0
  WHILE j < lim & '0' <= s%j <= '9' & j - i < 9 DO n, j := n * 10 + s%j - '0', j + 1   // a plain integer:
  UNLESS j < lim & ('0' <= s%j <= '9' | s%j = '.' | s%j = 'E') DO             // quickly
  { pend, etype := j, t_int
    RESULTIS n
  }
  dh, dl, pn, pg := 0, 0, 0, 0
  WHILE i < lim & isdigit(s%i) DO
  { TEST nd < 18 THEN { pdig(s%i - '0'); IF dh | dl | pn DO nd := nd + 1 } ELSE k := k + 1
    i := i + 1
  }
  IF i < lim & s%i = '.' DO
  { real := TRUE
    i := i + 1
    WHILE i < lim & isdigit(s%i) DO
    { IF nd < 18 DO { pdig(s%i - '0'); k := k - 1; IF dh | dl | pn DO nd := nd + 1 }
      i := i + 1
    }
  }
  IF i + 1 < lim & s%i = 'E' DO
  { LET j, x, neg = i + 1, 0, FALSE
    IF s%j = '-' | s%j = '+' DO { neg := s%j = '-'; j := j + 1 }
    IF j < lim & isdigit(s%j) DO
    { real := TRUE
      WHILE j < lim & isdigit(s%j) DO { IF x < 10000 DO x := x * 10 + s%j - '0'; j := j + 1 }
      k := k + (neg -> -x, x)
      i := j
    }
  }
  pend := i
  IF pg > 0 DO pfold()
  IF ~real & k = 0 & dh = 0 & dl >= 0 DO { etype := t_int; RESULTIS dl }
  IF dh = 0 & dl = 0 | k < -400 DO { rm := 0; RESULTIS mkreal() }
  IF k > 400 DO error(20, "Too big")
  TEST hwreals THEN
  { LET r = newtmp(2)
    etype := t_real
    realnorm(dh, dl, r)
    RESULTIS rscale10(r, k)
  }
  ELSE rnorm(dh, dl, 64, 0)
  RESULTIS rscale10(mkreal(), k)
}

// |r| as dn, nd significant digits (nd <= 9), times 10^(dp - nd + 1): dp is the first digit's power
AND decimal(r, nd) BE
{ LET a = rabs(r)
  LET p = fdiv((rex(a) - 1) * 30103, 100000)
  IF r!0 = 0 DO { dn, dp := 0, 0; RETURN }
  FOR tries = 1 TO 4 DO
  { LET n = rnearest(rscale10(a, nd - 1 - p))
    TEST n < 0 | n >= ipow10(nd) THEN p := p + 1
    ELSE TEST n < ipow10(nd - 1) THEN p := p - 1
    ELSE { dn, dp := n, p; RETURN }
  }
  dn, dp := ipow10(nd - 1), p
}
AND rnearest(t) = VALOF                                // a real >= 0 rounded, or -1 if 2^31 or more
{ LET m, e = t!0, rex(t)
  LET v = 0
  IF m = 0 RESULTIS 0
  IF e > 31 RESULTIS -1
  IF e <= 0 RESULTIS e = 0 -> 1, 0
  v := (m >> (32 - e)) + ((m >> (31 - e)) & 1)
  RESULTIS v < 0 -> -1, v
}

AND sput(c) BE { slen := slen + 1; sbuf%slen := c }
AND sdigits(n, k) BE                                   // n's k digits (leading zeros too)
{ LET d = VEC 10
  FOR i = k - 1 TO 0 BY -1 DO { d!i := n MOD 10; n := n / 10 }
  FOR i = 0 TO k - 1 DO sput('0' + d!i)
}
AND sint(n) BE                                         // an exponent
{ IF n < 0 DO { sput('-'); n := -n }
  IF n >= 10 DO sint(n / 10)
  sput('0' + n MOD 10)
}

// r as PRINT shows it under @%-like f: byte 2 the format (0 general, 1 E, 2 fixed), byte 1 the digits
AND realstr(r, f) = VALOF
{ LET typ, nd = (f >> 16) & 255, (f >> 8) & 255
  LET dg = VEC 10
  LET s = 0
  slen := 0
  TEST typ = 2 THEN                                    // fixed: nd places
  { LET n = rnearest(rscale10(rabs(r), nd))
    TEST n < 0 THEN typ := 0
    ELSE
    { LET k, p = 1, n / 10
      IF rsg(r) & n ~= 0 DO sput('-')
      WHILE p > 0 DO k, p := k + 1, p / 10
      IF k <= nd DO k := nd + 1
      sdigits(n / ipow10(nd), k - nd)
      IF nd > 0 DO { sput('.'); sdigits(n MOD ipow10(nd), nd) }
    }
  }
  ELSE TEST typ = 1 THEN                               // E: nd significant digits
  { IF rsg(r) & r!0 ~= 0 DO sput('-')
    IF nd < 1 DO nd := 1
    IF nd > 9 DO nd := 9
    decimal(r, nd)
    sdigits(dn / ipow10(nd - 1), 1)
    IF nd > 1 DO { sput('.'); sdigits(dn MOD ipow10(nd - 1), nd - 1) }
    sput('E'); sint(dp)
  }
  ELSE typ := 0
  IF typ = 0 DO                                        // general: nd significant digits at most
  { LET last = 0
    IF rsg(r) & r!0 ~= 0 DO sput('-')
    IF nd < 1 | nd > 9 DO nd := 9
    decimal(r, nd)
    FOR i = nd - 1 TO 0 BY -1 DO { dg!i := dn MOD 10; dn := dn / 10 }
    last := nd - 1
    WHILE last > 0 & dg!last = 0 DO last := last - 1
    TEST dp < -1 | dp >= nd THEN                       // BBC BASIC: 0.05 is 5E-2
    { sput('0' + dg!0)
      IF last > 0 DO { sput('.'); FOR i = 1 TO last DO sput('0' + dg!i) }
      sput('E'); sint(dp)
    }
    ELSE TEST dp >= 0 THEN
    { FOR i = 0 TO dp DO sput('0' + dg!i)
      IF last > dp DO { sput('.'); FOR i = dp + 1 TO last DO sput('0' + dg!i) }
    }
    ELSE
    { sput('0'); sput('.')
      FOR i = 0 TO last DO sput('0' + dg!i)
    }
  }
  s := tmpstr(slen)
  FOR i = 1 TO slen DO s%i := sbuf%i
  etype := t_str
  RESULTIS s
}

// ---- the functions: argument reduction, then short series
// the series' coefficients, packed reals (k a word pair): sin's (-1)^k / (2k+1)!, cos's (-1)^k / (2k)!,
// exp's 1 / k!, atn's (-1)^k / (2k+1), ln's 1 / (2k+1)
AND sinc() = TABLE #x80000000, #x802, #xAAAAAAAB, #x7FD, #x88888889, #x7F4, #xD00D00D0, #x7E9, #xB8EF1D2B,
            #x7DC, #xD7322B40, #x7CF, #xB092309D, #x7C0
AND cosc() = TABLE #x80000000, #x802, #x80000000, #x801, #xAAAAAAAB, #x7F8, #xB60B60B6, #x7EF, #xD00D00D0,
            #x7E2, #x93F27DBC, #x7D7, #x8F76C780, #x7C8, #xC9CBA546, #x7B9
AND expc() = TABLE #x80000000, #x802, #x80000000, #x802, #x80000000, #x800, #xAAAAAAAB, #x7FC, #xAAAAAAAB,
            #x7F8, #x88888889, #x7F4, #xB60B60B6, #x7EE, #xD00D00D0, #x7E8, #xD00D00D0, #x7E2,
            #xB8EF1D2B, #x7DC, #x93F27DBC, #x7D6, #xD7322B40, #x7CE
AND atnc() = TABLE #x80000000, #x802, #xAAAAAAAB, #x7FF, #xCCCCCCCD, #x7FC, #x92492492, #x7FD, #xE38E38E4,
            #x7FA, #xBA2E8BA3, #x7FB, #x9D89D89E, #x7FA, #x88888889, #x7FB, #xF0F0F0F1, #x7F8
AND lnc() = TABLE #x80000000, #x802, #xAAAAAAAB, #x7FE, #xCCCCCCCD, #x7FC, #x92492492, #x7FC, #xE38E38E4,
           #x7FA, #xBA2E8BA3, #x7FA, #x9D89D89E, #x7FA, #x88888889, #x7FA, #xF0F0F0F1, #x7F8

AND rhorn(x, c, n) = VALOF                             // c!0 + c!1 x + ... + c!n x^n (c's pairs), Horner's way
{ LET s = c + 2 * n
  FOR k = n - 1 TO 0 BY -1 DO s := radd(rmul(s, x), c + 2 * k, 0)
  RESULTIS s
}

// x = m * 2^ep: its root is that of N = m * 2^32 (or 2^31, ep odd) times 2^((ep - 32) / 2) (or
// (ep - 31) / 2). N's root r, rounded: the top 16 bits (s) a pair of N's bits at a time, the rest a
// Newton step (from above) from s, then corrected (at most 3 times), and rounded (N - r^2 > r)
AND fsqr(x) = VALOF
{ UNLESS hwreals RESULTIS fsqrsw(x)
  IF x!0 = 0 RESULTIS x
  IF rsg(x) DO error(21, "-ve root")
  { LET r = newtmp(2)
    etype := t_real
    realsqr(x, r)
    RESULTIS r
  }
}
AND fsqrsw(x) = VALOF
{ LET v = VEC 1
  LET m, ep = x!0, rex(x) - 32
  LET hi, lo, s, rem, q, r, er, dh, dl = m, 0, 0, 0, 0, 0, ep / 2 + 16, 0, 0
  IF m = 0 RESULTIS x
  IF rsg(x) DO error(21, "-ve root")
  IF (ep & 1) ~= 0 DO hi, lo, er := m >> 1, m << 31, (ep - 31) / 2 + 32
  FOR i = 30 TO 0 BY -2 DO
  { LET t = ?
    rem, s := rem << 2 | ((hi >> i) & 3), s << 1
    t := s + s + 1
    IF rem >= t DO rem, s := rem - t, s + 1
  }
  rem := rem << 15 | lo >> 17                          // rem * 2^32 + lo, over 2s * 2^16
  q := ((rem >> 1) / s) << 1                           // (unsigned)
  IF rem - q * s >= s DO q := q + 1
  IF q > #xFFFF DO q := #xFFFF
  r := s << 16 | q
  sq64(r, v)
  WHILE ult(hi, v!0) | v!0 = hi & ult(lo, v!1) DO { r := r - 1; sq64(r, v) }
  dl, dh := lo - v!1, hi - v!0 - (ult(lo, v!1) -> 1, 0)  // N - r^2 (33 bits)
  IF dh > (r >> 31) | dh = (r >> 31) & ult(r << 1, dl) DO   // > 2r: r one too small
  { r := r + 1; sq64(r, v)
    dl, dh := lo - v!1, hi - v!0 - (ult(lo, v!1) -> 1, 0)
  }
  IF dh > 0 | ult(r, dl) DO r := r + 1
  TEST r = 0 THEN rm, re := signbit, er + 1 ELSE rm, re := r, er   // (rounded up to 2^32)
  rs := 0
  RESULTIS mkreal()
}
AND sq64(r, v) BE                                      // r * r (unsigned) into v!0 (high), v!1
{ LET a1, a0 = r >> 16, r & #xFFFF
  LET p0, p1 = a0 * a0, a0 * a1
  LET mid = p1 + p1
  LET lo = p0 + (mid << 16)
  v!0 := a1 * a1 + (mid >> 16) + (ult(mid, p1) -> #x10000, 0) + (ult(lo, p0) -> 1, 0)
  v!1 := lo
}

AND fsincos(x, c) = VALOF                              // sin x (c 0) or cos x (c 1)
{ LET n = rround(rmul(x, rk(#xA2F9836E, 0)))           // x / (pi / 2), then x less n * pi / 2 in two parts
  LET r = 0
  IF n > 1000000 | n < -1000000 DO error(23, "Accuracy lost")
  r := radd(x, rmul(rint(n), rk(#xC90FDA00, 1)), 1)
  r := radd(r, rmul(rint(n), rk(#xA22168C2, -23)), 1)
  n := n + c
  TEST (n & 1) = 0 THEN r := rmul(r, rhorn(rmul(r, r), sinc(), 6))   // sin r, or cos r for an odd quadrant
  ELSE r := rhorn(rmul(r, r), cosc(), 7)
  RESULTIS (n & 2) = 0 -> r, rneg(r)
}
AND fsin(x) = fsincos(x, 0)
AND fcos(x) = fsincos(x, 1)
AND ftan(x) = rdiv(fsincos(x, 0), fsincos(x, 1))

AND fatn(x) = VALOF
{ LET one, y, inv, add6 = rint(1), rabs(x), FALSE, FALSE
  LET s = 0
  IF rcmp(y, one) > 0 DO inv, y := TRUE, rdiv(one, y)
  IF rcmp(y, rk(#x8930A2F5, -1)) > 0 DO                // beyond tan 15 degrees: atn y = pi/6 + atn y'
  { LET r3 = rk(#xDDB3D743, 1)
    y := rdiv(radd(rmul(y, r3), one, 1), radd(y, r3, 0))
    add6 := TRUE
  }
  s := rmul(y, rhorn(rmul(y, y), atnc(), 8))
  IF add6 DO s := radd(s, rk(#x860A91C1, 0), 0)
  IF inv DO s := radd(rk(#xC90FDAA2, 1), s, 1)
  RESULTIS rsg(x) -> rneg(s), s
}
AND fasn(x) = VALOF
{ LET one = rint(1)
  LET c = rcmp(rabs(x), one)
  IF c > 0 DO error(21, "-ve root")
  IF c = 0 DO { LET h = rk(#xC90FDAA2, 1); RESULTIS rsg(x) -> rneg(h), h }
  RESULTIS fatn(rdiv(x, fsqr(radd(one, rmul(x, x), 1))))
}
AND facs(x) = radd(rk(#xC90FDAA2, 1), fasn(x), 1)

AND fexp(x) = VALOF
{ LET n, r = 0, 0
  IF rcmp(x, rint(89)) > 0 DO error(24, "Exp range")
  IF rcmp(x, rint(-710)) < 0 DO { rm := 0; RESULTIS mkreal() }
  n := rround(rmul(x, rk(#xB8AA3B29, 1)))             // x / ln 2; x less n * ln 2 in two parts
  r := radd(x, rmul(rint(n), rk(#xB1721700, 0)), 1)
  r := radd(r, rmul(rint(n), rk(#xF7D1CF7A, -24)), 1)
  RESULTIS rscale2(rhorn(r, expc(), 11), n)
}

AND fln(x) = VALOF                                     // e ln 2 + ln f, f in [0.71, 1.42)
{ LET e, one, f, t, s = 0, rint(1), 0, 0, 0
  IF x!0 = 0 | rsg(x) DO error(22, "Log range")
  e := rex(x)
  rm, re, rs := x!0, 0, 0
  IF ult(x!0, #xB504F334) DO re, e := 1, e - 1
  f := mkreal()
  t := rdiv(radd(f, one, 1), radd(f, one, 0))          // ln f = 2 (t + t^3/3 + ...)
  s := rscale2(rmul(t, rhorn(rmul(t, t), lnc(), 8)), 1)
  RESULTIS radd(s, rmul(rint(e), rk(#xB17217F8, 0)), 0)
}

AND fpow(a, b) = VALOF                                 // a ^ b
{ LET m, e = b!0, rex(b)
  IF m = 0 | 0 < e <= 31 & (m << e) = 0 DO            // a whole power: by squaring
  { LET n = rtrunc(b)
    LET k, r, p = ABS n, rint(1), a
    IF n < 0 DO p := rdiv(r, a)                        // (1/a)^k: underflows rather than overflows
    UNTIL k = 0 DO
    { IF (k & 1) ~= 0 DO r := rmul(r, p)
      k := k >> 1
      IF k DO p := rmul(p, p)
    }
    RESULTIS r
  }
  IF a!0 = 0 RESULTIS a
  IF rsg(a) DO error(22, "Log range")
  RESULTIS fexp(rmul(b, fln(a)))
}

// ---------------------------------------------------------------- expressions
AND intval(v) = VALOF
{ IF etype = t_str DO error(6, "Type mismatch")
  IF etype = t_real DO { etype := t_int; RESULTIS rtrunc(v) }
  RESULTIS v
}

AND strval(v) = VALOF
{ UNLESS etype = t_str DO error(6, "Type mismatch")
  RESULTIS v
}

AND intexpr() = intval(expr())
AND strexpr() = strval(expr())

// Expressions: precedence climbing, the levels in optab (BBC BASIC's): 1 OR EOR, 2 AND, 3 the
// comparisons and shifts, 4 + -, 5 * / DIV MOD, 6 ^. All are left associative.
AND expr() = exprp(1)

AND exprp(minp) = VALOF
{ LET a = factor()
  { LET c = 0%ptr
    LET p, op, ta = 0, 0, etype
    IF c = ' ' DO c := nextc()
    p := optab!c                                       // (program text is all below 256)
    IF p < minp RESULTIS a
    op := c
    TEST p = 3 THEN
    { LET c1 = 0%(ptr + 1)
      op := c = '=' -> 1,
            c = '<' -> (c1 = '>' -> 2, c1 = '=' -> 5, c1 = '<' -> 7, 3),
            (c1 = '=' -> 6, c1 = '>' -> (0%(ptr + 2) = '>' -> 9, 8), 4)
      ptr := ptr + (op = 9 -> 3, op = 2 | op >= 5 -> 2, 1)
    }
    ELSE ptr := ptr + 1
    IF ta = t_str & op ~= '+' & op ~= '-' & op > 6 DO error(6, "Type mismatch")
    a := binop(op, a, ta, (p = 6 -> factor(), exprp(p + 1)))
  } REPEAT
}

AND compare(a, ta, b) = VALOF                          // a's type ta, b's etype: <0, 0 or >0
{ TEST ta = t_str THEN
  { UNLESS etype = t_str DO error(6, "Type mismatch")
    FOR i = 1 TO (a%0 < b%0 -> a%0, b%0) DO
      UNLESS a%i = b%i RESULTIS a%i - b%i
    RESULTIS a%0 - b%0
  }
  ELSE
  { LET tb = etype
    IF tb = t_str DO error(6, "Type mismatch")
    IF ta = t_int & tb = t_int RESULTIS (a < b -> -1, a > b -> 1, 0)
    RESULTIS rcmp(rv(a, ta), rv(b, tb))
  }
}

// a op b: a's type ta, b's etype (a isn't a string unless op is + - or a comparison)
AND binop(op, a, ta, b) = VALOF
{ IF op <= 6 DO                                        // the comparisons
  { LET r = compare(a, ta, b)
    etype := t_int
    RESULTIS op = 1 -> r = 0, op = 2 -> r ~= 0, op = 3 -> r < 0, op = 4 -> r > 0, op = 5 -> r <= 0, r >= 0
  }
  IF ta = t_str DO                                     // + -
  { LET s = 0
    UNLESS op = '+' & etype = t_str DO error(6, "Type mismatch")
    IF a%0 + b%0 > 255 DO error(19, "String too long")
    s := tmpstr(a%0 + b%0)
    FOR i = 1 TO a%0 DO s%i := a%i
    FOR i = 1 TO b%0 DO s%(a%0 + i) := b%i
    etype := t_str
    RESULTIS s
  }
  IF etype = t_str DO error(6, "Type mismatch")
  { LET tb = etype                                     // + - * overflow to a real, as in BBC BASIC
    SWITCHON op INTO
    { CASE '+': CASE '-':
        IF ta = t_int & tb = t_int DO
        { LET r = op = '+' -> a + b, a - b
          TEST op = '+' THEN IF ((a NEQV r) & (b NEQV r)) >= 0 DO { etype := t_int; RESULTIS r }
          ELSE IF ((a NEQV b) & (a NEQV r)) >= 0 DO { etype := t_int; RESULTIS r }
        }
        RESULTIS radd(rv(a, ta), rv(b, tb), op = '-' -> 1, 0)
      CASE '**':
        IF ta = t_int & tb = t_int DO
        { LET r = 0
          IF -46341 < a < 46341 & -46341 < b < 46341 DO { etype := t_int; RESULTIS a * b }
          r := rmul(rint(a), rint(b))
          IF rfits(r) DO { etype := t_int; RESULTIS rtrunc(r) }
          RESULTIS r
        }
        RESULTIS rmul(rv(a, ta), rv(b, tb))
      CASE '/': RESULTIS rdiv(rv(a, ta), rv(b, tb))
      CASE '^': RESULTIS fpow(rv(a, ta), rv(b, tb))
    }
    a, b := iv(a, ta), iv(b, tb)
  }
  etype := t_int
  SWITCHON op INTO
  { CASE tk_div: CASE tk_mod:
      IF b = 0 DO error(18, "Division by zero")
      RESULTIS op = tk_mod -> a MOD b, a / b
    CASE tk_or: RESULTIS a | b
    CASE tk_eor: RESULTIS a NEQV b
    CASE tk_and: RESULTIS a & b
    CASE 7: RESULTIS b >= 32 -> 0, a << b
    CASE 9: RESULTIS b >= 32 -> 0, a >> b
    CASE 8: RESULTIS b >= 32 -> (a < 0 -> -1, 0), a < 0 -> ~((~a) >> b), a >> b
  }
  RESULTIS 0
}

// a function's bracketed arguments: ( already taken for TAB( LEFT$( and the like
AND arg1() = VALOF { LET v = expr(); expect(')', 27, "Missing )"); RESULTIS v }
AND comma() BE expect(',', 5, "Missing ,")

AND substr(s, from, n) = VALOF                         // n characters of s from from (1...)
{ LET r = 0
  IF from < 1 DO from := 1
  IF n > s%0 - from + 1 DO n := s%0 - from + 1
  IF n < 0 DO n := 0
  r := tmpstr(n)
  FOR i = 1 TO n DO r%i := s%(from + i - 1)
  etype := t_str
  RESULTIS r
}

AND chrstr(c) = VALOF { LET s = tmpstr(1); s%1 := c & 255; etype := t_str; RESULTIS s }

AND valof(s) = VALOF                                   // VAL: a number at the start of s, or 0
{ LET i, v, neg = 1, 0, FALSE
  WHILE i <= s%0 & s%i = ' ' DO i := i + 1
  IF i <= s%0 & (s%i = '-' | s%i = '+') DO { neg := s%i = '-'; i := i + 1 }
  v := parsenum(s, i, s%0 + 1)
  UNLESS neg RESULTIS v
  IF etype = t_real RESULTIS rneg(v)
  RESULTIS -v
}

AND rnd() = VALOF                                      // xorshift32
{ seed := seed NEQV (seed << 13)
  seed := seed NEQV (seed >> 17)
  seed := seed NEQV (seed << 5)
  RESULTIS seed
}

// a key for GET and INKEY: Esc (27, from the keyboard or the UART) is an Escape error, as on the BBC
// Micro (09/12/2026; the keyboard's Escape flag cleared with it)
AND key(k) = VALOF
{ prow := 0                                            // (page mode: the keyboard read)
  IF k = 27 DO { plat_escape(); UNLESS escoff DO error(17, "Escape") }   // (*ESC OFF: the flag cleared)
  // the editing keys (17/12/2026): from the ROM's codes, #x80 on: up, down, left, right, Home, End, Page Up,
  // Page Down, Insert, Delete, to the BBC's (136 left, 137 right, 138 down, 139 up) and Russell's (130-135)
  IF #x80 <= k <= #x89 RESULTIS (TABLE 139, 138, 136, 137, 130, 131, 132, 133, 134, 135)!(k - #x80)
  RESULTIS k
}

AND inkey(cs) = VALOF                                  // a key within cs centiseconds, or -1
{ LET t = plat_time() + cs
  prow := 0
  { LET k = plat_readkey()
    IF k >= 0 RESULTIS key(k)
    IF plat_time() >= t RESULTIS -1
    escchk()
  } REPEAT
}

AND factor() = VALOF
{ LET c = 0%ptr
  IF c = ' ' DO c := nextc()
  IF (ctab!c & c_namestart) ~= 0 DO                    // a variable (program text is all below 256)
  { LET p = ptr
    LET a = 0
    IF (page <= p < top | liblo <= p < libtop) DO                              // varref's cache, here for a simple variable
    { LET h = vcache + (p & (vcsize - 1)) * 4
      IF h!0 = p DO
      { LET k = h!2
        IF k = k_int DO
        { LET v = !(h!3)
          ptr, etype := h!1, t_int
          RESULTIS 0%ptr = '?' | 0%ptr = '!' -> indirect(v), v
        }
        IF k = k_num DO
        { a := h!3
          ptr, etype := h!1, a!0
          a := etype = t_real -> a + 1, a!1
          RESULTIS 0%ptr = '?' | 0%ptr = '!' -> indirect(a), a
        }
      }
    }
    a := varref(FALSE)
    UNLESS a DO
    { IF asmsoft DO { etype := t_int; RESULTIS statics!('P' - '@') }   // the assembler, errors off: a forward label
      error(26, "No such variable")
    }
    TEST vkind = k_int THEN { etype := t_int; a := !a } ELSE a := varvalue(a, vkind)
    RESULTIS 0%ptr = '?' | 0%ptr = '!' -> indirect(a), a
  }
  ptr := ptr + 1
  SWITCHON c INTO
  { DEFAULT:
      error(16, "Syntax error")

    CASE '0': CASE '1': CASE '2': CASE '3': CASE '4':
    CASE '5': CASE '6': CASE '7': CASE '8': CASE '9':
    CASE '.':                                          // a number in the program is read once: ncache
    { LET p = ptr - 1                                  // keeps, by its place, the place after it, its
      LET h, v = 0, 0                                  // type and its value (a real's two words)
      IF (page <= p < top | liblo <= p < libtop) DO
      { h := ncache + (p & (ncsize - 1)) * 5
        IF h!0 = p DO
        { ptr, etype := h!1, h!2
          RESULTIS etype = t_int -> h!3, h + 3
        }
      }
      v := parsenum(0, p, maxint)
      ptr := pend
      IF h DO
      { h!0, h!1, h!2 := p, ptr, etype
        TEST etype = t_int THEN h!3 := v ELSE h!3, h!4 := v!0, v!1
      }
      RESULTIS v
    }

    CASE '-':
    { LET v = factor()
      IF etype = t_str DO error(6, "Type mismatch")
      IF etype = t_real RESULTIS rneg(v)
      IF v = minint RESULTIS rneg(rint(v))
      RESULTIS -v
    }
    CASE '+': { LET v = factor(); IF etype = t_str DO error(6, "Type mismatch"); RESULTIS v }
    CASE '?': CASE '!':                                // ?a: the byte at a; !a: the 4 bytes (low first)
    { LET a = intval(factor())
      etype := t_int
      RESULTIS c = '?' -> 0%a, peekw(a)
    }
    CASE '(': RESULTIS arg1()

    CASE '&':
    { LET v, n = 0, 0
      WHILE hexval(0%ptr) >= 0 DO { v := (v << 4) | hexval(0%ptr); ptr := ptr + 1; n := n + 1 }
      IF n = 0 DO error(28, "Bad hex")
      etype := t_int
      RESULTIS v
    }
    CASE '%':
    { LET v, n = 0, 0
      WHILE 0%ptr = '0' | 0%ptr = '1' DO { v := (v << 1) | (0%ptr - '0'); ptr := ptr + 1; n := n + 1 }
      IF n = 0 DO error(16, "Syntax error")
      etype := t_int
      RESULTIS v
    }
    CASE '"':
    { LET s, n, p = 0, 0, ptr                          // "" in a string is one "
      { IF 0%p = 13 DO error(9, "Missing *"")
        IF 0%p = '"' DO { UNLESS 0%(p + 1) = '"' BREAK; p := p + 1 }
        n, p := n + 1, p + 1
      } REPEAT
      s := tmpstr(n)
      FOR i = 1 TO n DO
      { IF 0%ptr = '"' DO ptr := ptr + 1
        s%i := 0%ptr
        ptr := ptr + 1
      }
      ptr := ptr + 1
      etype := t_str
      RESULTIS s
    }

    CASE tk_not: { LET v = intval(factor()); etype := t_int; RESULTIS ~v }
    CASE tk_fn: RESULTIS callproc(tk_fn)
    CASE tk_eval:
    { LET s = strval(factor())
      LET p, b, v = ptr, evbuf * 4, 0
      0%(b + tokenise(s, 1, b)) := 13
      ptr := b
      v := expr()
      UNLESS nextc() = 13 DO error(16, "Syntax error")
      ptr := p
      RESULTIS v
    }
    CASE tk_true: etype := t_int; RESULTIS -1
    CASE tk_false: etype := t_int; RESULTIS 0
    CASE tk_abs:
    { LET v = factor()
      IF etype = t_str DO error(6, "Type mismatch")
      IF etype = t_real RESULTIS rabs(v)
      IF v = minint RESULTIS rabs(rint(v))
      RESULTIS ABS v
    }
    CASE tk_sgn:
    { LET v = factor()
      IF etype = t_str DO error(6, "Type mismatch")
      IF etype = t_real DO v := v!0 = 0 -> 0, rsg(v) -> -1, 1
      etype := t_int
      RESULTIS (v < 0 -> -1, v > 0 -> 1, 0)
    }
    CASE tk_int:
    { LET v = factor()
      IF etype = t_str DO error(6, "Type mismatch")
      IF etype = t_real DO v := rfloor(v)
      etype := t_int
      RESULTIS v
    }
    CASE tk_sqr: RESULTIS fsqr(rfactor())
    CASE tk_sin: RESULTIS fsin(rfactor())
    CASE tk_cos: RESULTIS fcos(rfactor())
    CASE tk_tan: RESULTIS ftan(rfactor())
    CASE tk_atn: RESULTIS fatn(rfactor())
    CASE tk_asn: RESULTIS fasn(rfactor())
    CASE tk_acs: RESULTIS facs(rfactor())
    CASE tk_exp: RESULTIS fexp(rfactor())
    CASE tk_ln: RESULTIS fln(rfactor())
    CASE tk_log: RESULTIS rmul(fln(rfactor()), rk(#xDE5BD8A9, -1))
    CASE tk_deg: RESULTIS rmul(rfactor(), rk(#xE52EE0D3, 6))
    CASE tk_rad: RESULTIS rmul(rfactor(), rk(#x8EFA3513, -5))
    CASE tk_pi: RESULTIS rk(#xC90FDAA2, 2)
    CASE tk_rnd:
      etype := t_int
      IF 0%ptr = '(' DO
      { LET n = 0
        ptr := ptr + 1
        n := intval(arg1())
        IF n < 0 DO { seed := n; RESULTIS n }
        IF n = 0 DO { rnorm(seed, 0, 0, 0); RESULTIS mkreal() }   // the last number again
        IF n = 1 DO { rnorm(rnd(), 0, 0, 0); RESULTIS mkreal() }  // 0 <= RND(1) < 1
        RESULTIS 1 + ((rnd() >> 1) MOD n)
      }
      RESULTIS rnd()
    CASE tk_time: IF 0%ptr = '$' DO { ptr := ptr + 1; RESULTIS timestr() }
                  etype := t_int; RESULTIS plat_time() - timeoff
    CASE tk_openin: CASE tk_openout: CASE tk_openup:
    { LET s = strval(factor())
      LET n = chopen(s, c = tk_openout -> TRUE, c = tk_openup -> 2, FALSE)
      etype := t_int
      RESULTIS n
    }
    CASE tk_bget: { LET r = chanarg(); LET v = chbget(r); etype := t_int; RESULTIS v }
    CASE tk_eof:  { LET r = chanarg(); LET v = cheof(r); etype := t_int; RESULTIS v }
    CASE tk_ext:  { LET r = chanarg(); LET v = chext(r); etype := t_int; RESULTIS v }
    CASE tk_ptr:  { LET r = chanarg(); etype := t_int; RESULTIS r!ch_ptr }
    CASE tk_point:
    { LET x, y = intexpr(), 0
      comma(); y := intexpr()
      expect(')', 27, "Missing )")
      etype := t_int
      RESULTIS gpoint(x, y)
    }
    CASE tk_count: CASE tk_pos: etype := t_int; RESULTIS count
    CASE tk_vpos: etype := t_int; RESULTIS 0
    CASE tk_adval: intval(factor()); etype := t_int; RESULTIS 0   // no analogue inputs or buffers to report
    CASE tk_usr: { LET a = intval(factor()); LET r = mcall(a); etype := t_int; RESULTIS r }
    CASE tk_erl: etype := t_int; RESULTIS errline
    CASE tk_err: etype := t_int; RESULTIS errnum
    CASE tk_page: etype := t_int; RESULTIS page
    CASE tk_lomem: etype := t_int; RESULTIS lomem * 4
    CASE tk_himem: etype := t_int; RESULTIS himem * 4
    CASE tk_to:                                        // TOP is TO and P
      UNLESS 0%ptr = 'P' DO error(16, "Syntax error")
      ptr := ptr + 1
      etype := t_int
      RESULTIS top
    CASE tk_get: etype := t_int; RESULTIS key(rdch())
    CASE tk_gets: RESULTIS chrstr(key(rdch()))
    CASE tk_inkey:
    { LET n = intval(factor())
      etype := t_int
      RESULTIS (n < 0 -> (n >= -128 & plat_keydown(-n - 1) -> TRUE, FALSE), inkey(n))   // -(k+1): BBC key k held
    }
    CASE tk_inkeys:
    { LET n = intval(factor())
      LET k = (n < 0 -> -1, inkey(n))
      IF k < 0 DO { etype := t_str; RESULTIS emptystr }
      RESULTIS chrstr(k)
    }
    CASE tk_len: { LET s = strval(factor()); etype := t_int; RESULTIS s%0 }
    CASE tk_asc: { LET s = strval(factor()); etype := t_int; RESULTIS (s%0 = 0 -> -1, s%1) }
    CASE tk_chrs: RESULTIS chrstr(intval(factor()))
    CASE tk_val: RESULTIS valof(strval(factor()))
    CASE tk_strs:
    { LET hex = FALSE
      IF nextc() = '~' DO { hex := TRUE; ptr := ptr + 1 }
      { LET v = factor()
        LET s = etype = t_real & ~hex -> realstr(v, (statics!0 & #xFF000000) ~= 0 -> statics!0, #x90A),
                numstr(intval(v), hex)
        etype := t_str
        RESULTIS s
      }
    }
    CASE tk_lefts:
    { LET s = strexpr()
      LET n = 0
      comma(); n := intval(arg1())
      RESULTIS substr(s, 1, n)
    }
    CASE tk_rights:
    { LET s = strexpr()
      LET n = 0
      comma(); n := intval(arg1())
      IF n > s%0 DO n := s%0
      RESULTIS substr(s, s%0 - n + 1, n)
    }
    CASE tk_mids:
    { LET s = strexpr()
      LET from, n = 0, 255
      comma(); from := intexpr()
      IF nextc() = ',' DO { ptr := ptr + 1; n := intexpr() }
      expect(')', 27, "Missing )")
      RESULTIS substr(s, from, n)
    }
    CASE tk_strings:
    { LET n = intexpr()
      LET s, r = 0, 0
      comma(); s := strval(arg1())
      IF n < 0 DO n := 0
      IF n * s%0 > 255 DO error(19, "String too long")
      r := tmpstr(n * s%0)
      FOR i = 0 TO n - 1 FOR j = 1 TO s%0 DO r%(i * s%0 + j) := s%j
      etype := t_str
      RESULTIS r
    }
    CASE tk_instr:
    { LET s = strexpr()
      LET t, from = 0, 1
      comma(); t := strexpr()
      IF nextc() = ',' DO { ptr := ptr + 1; from := intexpr() }
      expect(')', 27, "Missing )")
      etype := t_int
      IF from < 1 DO from := 1
      FOR i = from TO s%0 - t%0 + 1 DO
      { LET ok = TRUE
        FOR j = 1 TO t%0 UNLESS s%(i + j - 1) = t%j DO { ok := FALSE; BREAK }
        IF ok RESULTIS i
      }
      RESULTIS 0
    }
  }
}

// ---------------------------------------------------------------- statements
// the memory operators (06/12/2026): addresses are bytes (DIM X% n gives n+1 bytes' address), as BASIC's
// PAGE, TOP and the like are; a word (!) is 4 bytes, low first, at any address
AND peekw(a) = 0%a | 0%(a + 1) << 8 | 0%(a + 2) << 16 | 0%(a + 3) << 24
AND pokew(a, v) BE FOR i = 0 TO 3 DO 0%(a + i) := v >> (8 * i)
AND indirect(v) = VALOF                                // v?x or v!x, after a variable's value v
{ LET op, b = 0%ptr, intval(v)
  ptr := ptr + 1
  b := b + intval(factor())
  etype := t_int
  RESULTIS op = '?' -> 0%b, peekw(b)
}
AND poke(op, a) BE                                     // ?a= or !a=: the value after the =
{ LET v = 0
  expect('=', 4, "Mistake")
  v := intexpr()
  TEST op = '?' THEN 0%a := v ELSE pokew(a, v)
}

AND doassign() BE
{ LET a, kind, c = 0, 0, 0%ptr
  IF c = ' ' DO c := nextc()
  IF c = '?' | c = '!' DO { ptr := ptr + 1; poke(c, intval(factor())); RETURN }
  UNLESS (ctab!c & c_namestart) ~= 0 DO error(4, "Mistake")
  wholeok := TRUE                                      // (a() = ...: element gives the array, a 0)
  a := varref(TRUE)
  wholeok := FALSE
  kind := vkind
  UNLESS a DO { arrayassign(wholearr, kind); RETURN }
  c := 0%ptr
  IF c = ' ' DO c := nextc()
  IF c = '?' | c = '!' DO                              // X%?n= and X%!n=
  { LET b = 0
    IF kind = k_str DO error(6, "Type mismatch")
    b := intval(varvalue(a, kind))
    ptr := ptr + 1
    poke(c, b + intval(factor()))
    RETURN
  }
  TEST (c = '+' | c = '-') & 0%(ptr + 1) = '=' THEN    // += and -=
  { LET v = 0
    ptr := ptr + 2
    v := expr()
    TEST kind = k_str THEN
    { LET old = varvalue(a, kind)
      LET s = 0
      UNLESS c = '+' & etype = t_str DO error(6, "Type mismatch")
      IF old%0 + v%0 > 255 DO error(19, "String too long")
      s := tmpstr(old%0 + v%0)
      FOR i = 1 TO old%0 DO s%i := old%i
      FOR i = 1 TO v%0 DO s%(old%0 + i) := v%i
      etype := t_str
      store(a, kind, s)
    }
    ELSE
    { LET tb = etype                                   // v's type
      LET old = varvalue(a, kind)
      LET ta = etype
      etype := tb
      store(a, kind, binop(c, old, ta, v))
    }
  }
  ELSE
  { UNLESS c = '=' DO error(4, "Mistake")
    ptr := ptr + 1
    store(a, kind, expr())
  }
}

// a() = v, w, ... (30/12/2026, as BASIC V): the elements in turn from the values (one value: every element),
// or a() = b(), a copy of an array of the same size and kind. e is a's entry, ptr after its ()
AND arrayassign(e, kind) BE
{ LET b, n, cs, i = e!2, 1, cellsize(kind), 0
  FOR d = 1 TO b!0 DO n := n * b!d
  expect('=', 4, "Mistake")
  { LET p = ptr
    LET k = getname()
    IF k & isarr & nextc() = ')' DO                    // a() = b()
    { LET f = findentry(nbuf, k, FALSE)
      LET c, m = 0, 1
      UNLESS f & f!2 & k = kind DO error(14, "Array")
      c := f!2
      FOR d = 1 TO c!0 DO m := m * c!d
      UNLESS m = n DO error(14, "Array")
      ptr := ptr + 1
      FOR j = 0 TO n - 1 DO
      { LET src, dst = c + 1 + c!0 + j * cs, b + 1 + b!0 + j * cs
        store(dst, kind, varvalue(src, kind))
      }
      RETURN
    }
    ptr := p
  }
  { LET v = expr()
    IF etype = t_real DO v := rcopy(v)
    TEST i = 0 & nextc() ~= ',' THEN                   // one value: all of them
      FOR j = 0 TO n - 1 DO { LET t = etype; store(b + 1 + b!0 + j * cs, kind, v); etype := t }
    ELSE IF i < n DO store(b + 1 + b!0 + i * cs, kind, v)
    i := i + 1
    UNLESS nextc() = ',' BREAK
    ptr := ptr + 1
  } REPEAT
}

// MID$(a$, p[, n]) = s$, LEFT$(a$[, n]) = s$, RIGHT$(a$[, n]) = s$ (30/12/2026, as BASIC V): a$'s characters
// replaced in place by s$'s, as many as fit (and n at most); a$'s length doesn't change
AND dosubassign(t) BE
{ LET a, s, l, from, n = 0, 0, 0, 1, 255
  a := varref(TRUE)
  UNLESS vkind = k_str DO error(6, "Type mismatch")
  IF t = tk_mids DO { comma(); from := intexpr() }
  IF nextc() = ',' DO { ptr := ptr + 1; n := intexpr() }
  expect(')', 27, "Missing )")
  expect('=', 4, "Mistake")
  s := strexpr()
  l := a!0 -> (a!0)%0, 0
  IF n > s%0 DO n := s%0
  IF t = tk_rights DO { IF n > l DO n := l; from := l - n + 1 }
  IF from < 1 DO from := 1
  IF n > l - from + 1 DO n := l - from + 1
  FOR i = 1 TO n DO (a!0)%(from + i - 1) := s%i
}

// TIME$ (30/12/2026), as the BBC Master's: "Wed,30 Dec 2026.14:31:00", a clock kept from plat_time(): from the
// calendar clock where there is one (the ULX3S's, plat_rtcget: read again each minute), else from 1 Jan 2026,
// until TIME$ = sets it (and the calendar clock): "Www,dd Mmm yyyy.hh:mm:ss", or only the date
// ("dd Mmm yyyy") or only the time ("hh:mm:ss"); a weekday given is ignored
AND mjd(y, m, d) = VALOF                              // the day number (MJD) of a date
{ m := m - 3
  IF m < 0 DO m, y := m + 12, y - 1
  RESULTIS d + (153 * m + 2) / 5 + y * 365 + y / 4 - y / 100 + y / 400 - 678882
}
AND ymd(day, v) BE                                     // its date: v!0, v!1, v!2 (datelib's FN_year, FN_month, FN_day)
{ LET j = day * 4 + 9728183
  LET k = (j REM 146097 & -4) + 3
  v!0 := j / 146097 * 100 + k / 1461 + ((k REM 1461 / 4 * 5 + 2) / 153 + 2) / 12 - 4800
  v!1 := ((k REM 1461 / 4 * 5 + 2) / 153 + 2) REM 12 + 1
  v!2 := (k REM 1461 / 4 * 5 + 2) REM 153 / 5 + 1
}
AND clknow(v) BE                                       // the day and the second now: from the calendar clock
{ LET t = 0                                            // if there is one and it is set, read again each minute
  UNLESS clkread & (~clkrtc | plat_time() - clkrd < 6000) DO
  { LET c = VEC 6                                      // (so that BASIC's own count doesn't drift from it)
    clkread, clkrd := TRUE, plat_time()
    TEST plat_rtcget(c)
    THEN clkday, clksec, clkcs := mjd(c!0, c!1, c!2), c!3 * 3600 + c!4 * 60 + c!5, clkrd
    ELSE clkrtc := FALSE
  }
  t := clksec + (plat_time() - clkcs) / 100
  v!0, v!1 := clkday + t / 86400, t REM 86400
}
AND timestr() = VALOF
{ LET v = VEC 1
  LET s = tmpstr(24)
  LET w = VEC 2
  LET y, m, d = 0, 0, 0
  clknow(v)
  ymd(v!0, w)
  y, m, d := w!0, w!1, w!2
  FOR i = 1 TO 3 DO s%i := "SunMonTueWedThuFriSat"%((v!0 + 3) REM 7 * 3 + i)
  s%4 := ','
  s%5, s%6, s%7 := '0' + d / 10, '0' + d REM 10, ' '
  FOR i = 1 TO 3 DO s%(7 + i) := "JanFebMarAprMayJunJulAugSepOctNovDec"%((m - 1) * 3 + i)
  s%11 := ' '
  FOR i = 0 TO 3 DO { s%(15 - i) := '0' + y REM 10; y := y / 10 }
  s%16 := '.'
  { LET t = v!1
    s%17, s%18, s%19 := '0' + t / 36000, '0' + t / 3600 REM 10, ':'
    s%20, s%21, s%22 := '0' + t / 600 REM 6, '0' + t / 60 REM 10, ':'
    s%23, s%24 := '0' + t REM 60 / 10, '0' + t REM 10
  }
  etype := t_str
  RESULTIS s
}
AND clknum(s, i, n) = VALOF                             // n digits at i in s, or -1
{ LET x = 0
  FOR k = i TO i + n - 1 DO { UNLESS k <= s%0 & '0' <= s%k <= '9' RESULTIS -1; x := x * 10 + s%k - '0' }
  RESULTIS x
}
AND settime(s) BE
{ LET v = VEC 1
  LET i, day, sec = 1, -1, -1
  clknow(v)
  IF s%0 >= 4 & s%4 = ',' DO i := 5                     // the weekday
  IF i + 10 <= s%0 & s%(i + 2) = ' ' DO                  // dd Mmm yyyy
  { LET d, y, m = clknum(s, i, 2), clknum(s, i + 7, 4), 0
    FOR k = 0 TO 11 DO
    { LET ok = TRUE
      FOR c = 1 TO 3 UNLESS capitalch(s%(i + 2 + c)) = "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"%(k * 3 + c) DO ok := FALSE
      IF ok DO m := k + 1
    }
    IF d < 1 | m = 0 | y < 0 DO error(0, "Bad date")
    day := mjd(y, m, d)
    i := i + 11
    IF i <= s%0 & s%i = '.' DO i := i + 1
  }
  IF i + 7 <= s%0 & s%(i + 2) = ':' & s%(i + 5) = ':' DO   // hh:mm:ss
  { LET h, mi, se = clknum(s, i, 2), clknum(s, i + 3, 2), clknum(s, i + 6, 2)
    IF h < 0 | h > 23 | mi < 0 | mi > 59 | se < 0 | se > 59 DO error(0, "Bad time")
    sec := h * 3600 + mi * 60 + se
    i := i + 8
  }
  IF day < 0 & sec < 0 | i <= s%0 DO error(0, "Bad time")
  clkday := day >= 0 -> day, v!0
  clksec := sec >= 0 -> sec, v!1
  clkcs := plat_time()
  { LET c = VEC 6                                      // the calendar clock too, if there is one (2000-2099)
    ymd(clkday, c)
    c!3, c!4, c!5 := clksec / 3600, clksec / 60 REM 60, clksec REM 60
    clkrtc := plat_rtcset(c)                           // (FALSE: none, or a year it can't keep: BASIC's own)
    clkread, clkrd := TRUE, plat_time()
  }
}

// Where BASIC's memory lies in the data cache (21/12/2026). It is direct mapped, so two places a multiple of
// 4096 words apart (8192 on the ULX3S) share a line and push each other out of it. The statics, the stack and
// the start of the program's memory are used all the time, and where they fall changes with BASIC's size: with
// the stack on the statics, integer loops ran at half speed. So start() puts them apart, whatever the
// addresses: the stack from 128 words after the statics (modulo 8192, the ULX3S's data cache and a multiple of the
// Tang Nano's), the program from 768 after them.
AND start() = VALOF                                  // (mid-file: the native build's Cintcode calls reach +-32K bytes)
{ LET a = @page                                      // (the first static; about 110 words of them)
  RESULTIS deeper(a + 128)
}
AND deeper(want) = VALOF                             // basicmain with its frames from want on, modulo 8192
{ LET v = VEC 28                                     // (a frame is under 64 words, so none steps over the place)
  LET k = plat_align(v, want)
  RESULTIS 0 < k <= 8192 - 64 -> deeper(want), basicmain()
}
AND basicmain() = VALOF
{ LET mem, words = 0, 0
  plat_init()
  hwreals := plat_hwreals()
  conin, conout := input(), output()
  chans := getvec(maxch * chsize)
  FOR i = 0 TO maxch * chsize DO chans!i := 0
  startarg := plat_arg()
  kwname, kwflag, kwlist := getvec(255 + 16), getvec(255 + 16), getvec(255)
  statics, hasht := getvec(26), getvec(hashsize - 1)
  ibuf, lbuf, nbuf, errbuf := getvec(linewords), getvec(70), getvec(maxname + 1), getvec(70)
  edhist := edhistory()
  forstk, repstk, substk := getvec(maxfor * forsize), getvec(2 * maxrep), getvec(2 * maxsub)
  whilestk, bcache := getvec(2 * maxwhile), getvec(bcsize * 3)
  tmpvec := getvec(tmpwords + 64)
  localstk, pbuf, evbuf := getvec(maxlocal * localsize), getvec(maxname + 1), getvec(linewords)
  emptystr := getvec(1)
  vduq := getvec(9)
  sbuf := getvec(16)
  gfxinit()
  emptystr!0 := 0
  kwinit()
  ctinit()
  vcache, icache, lcache := getvec(vcsize * 4), getvec(icsize * 2), getvec(lcsize * 2)
  ncache, pcache := getvec(ncsize * 5), getvec(pcsize * 3)
  libs, libnames, libibuf, libcell := getvec(maxlibs), getvec(maxlibs * 32), getvec(linewords), getvec(1)
  libcell!0, libcell!1 := "/BBC/lib/", 0                // @lib$ (its room 0: a new string if it is set)
  FOR i = 0 TO 26 DO statics!i := 0
  statics!0 := #x90A                                   // @%
  words := plat_memsize()
  mem := getvec(words)
  UNLESS mem DO { writes("OPC7 BASIC: no memory*n"); RESULTIS 20 }
  { LET k = plat_align(mem, @page + 768)             // (see start)
    mem, words := mem + k, words - k
  }
  page := mem * 4
  memstart := mem                                      // (PAGE= may move page)
  himem := mem + words
  memtop := himem
  tmpbase := tmpvec
  donew()
  oldb0 := -1
  writef("OPC7 BASIC*n*n")
  errlev := level()
  errlab, endlab, quitlab := lab_err, lab_end, lab_quit
  GOTO lab_end

lab_err:
  wholeok, ontsub := FALSE, -1
  IF installing DO page, top, installing := instpage, insttop, FALSE   // (an error in INSTALL's file)
  tmpbase, calldepth, lsp := tmpvec, 0, 0
  asmsoft, vduneed := FALSE, 0
  selectinput(conin); selectoutput(conout)
  IF loadscb DO { endstream(loadscb); loadscb := 0 }
  IF savescb DO { endstream(savescb); savescb := 0 }
  IF onerrptr DO                                       // ON ERROR: its statements, the stacks emptied
  { forsp, repsp, subsp, whilesp := 0, 0, 0, 0
    ptr, curline := onerrptr, onerrline
    execute()
    GOTO lab_end
  }
  newl()
  outs(errmsg)
  IF errline DO { writes(" at line "); outs(numstr(errline, FALSE)) }
  newl()

lab_end:
  tmpbase, calldepth, lsp := tmpvec, 0, 0
  onerrptr := 0                                        // back at the prompt: the default handler (as Brandy)
  ontptr, ontsub, stepmask := 0, -1, 255             // and no ON TIME
  IF startarg DO                                       // BASIC name: CHAIN name
  { LET s = startarg
    startarg := 0
    curline := 0
    doload(s)
    dorun()
    execute()
  }
  { vduneed := 0                                       // (an unfinished VDU sequence is dropped)
    IF escoff DO { escoff := FALSE; plat_escape() }    // (*ESC OFF ends with the program)
    IF count DO newl()
    out('>')
    UNLESS readline() BREAK
    { LET i = 1
      WHILE i <= lbuf%0 & lbuf%i = ' ' DO i := i + 1
      IF i > lbuf%0 LOOP
      curline := 0
      TEST isdigit(lbuf%i) THEN progline(i, -1)       // a program line
      ELSE
      { LET len = 0
        curline := 0
        len := tokenise(lbuf, i, ibuf * 4)
        0%(ibuf * 4 + len) := 13
        ptr := ibuf * 4
        execute()
      }
    }
  } REPEAT

lab_quit:
  chcloseall()
  RESULTIS 0
}

// PRINT's and INPUT's TAB(x) (spaces to column x, after a new line if past it) and TAB(x, y) (the
// cursor moved), after the TAB(; and SPC n
AND dotab() BE
{ LET x = intexpr()
  TEST nextc() = ',' THEN
  { LET y = 0
    ptr := ptr + 1
    y := intexpr()
    tabxy(x, y)
  }
  ELSE
  { IF count > x DO newl()
    WHILE count < x DO out(' ')
  }
  expect(')', 27, "Missing )")
}

AND dospc() BE { LET n = intval(factor()); FOR i = 1 TO n DO out(' ') }

AND doprint() BE
{ LET just, hex, last = TRUE, FALSE, 0
  IF nextc() = '#' DO { doprintfile(); RETURN }
  { LET c = nextc()
    IF endofstmt(c) BREAK
    ptr := ptr + 1
    SWITCHON c INTO
    { CASE ';': just, last := FALSE, ';'; ENDCASE
      CASE ',':
      { LET w = width()
        IF w > 0 UNTIL count MOD w = 0 DO out(' ')
        just, last := TRUE, ','
        ENDCASE
      }
      CASE '*'': newl(); last := 0; ENDCASE
      CASE '~': hex := TRUE; ENDCASE
      CASE tk_tab: dotab(); last := 0; ENDCASE
      CASE tk_spc: dospc(); last := 0; ENDCASE
      DEFAULT:
      { LET v = 0
        ptr := ptr - 1
        v := expr()
        TEST etype = t_str THEN outs(v)
        ELSE
        { LET s = etype = t_real & ~hex -> realstr(v, statics!0), numstr(intval(v), hex)
          IF just FOR i = s%0 + 1 TO width() DO out(' ')
          outs(s)
        }
        hex, last := FALSE, 0
      }
    }
  } REPEAT
  UNLESS last = ';' DO newl()
}

// GOTO, GOSUB, ON, THEN n: a line number's line is found once (lcache, by its number: emptied with
// the other caches whenever the program changes or runs)
AND dogoto(n) BE
{ LET h = lcache + (n & (lcsize - 1)) * 2
  LET l = h!1
  UNLESS h!0 = n DO
  { l := findline(n)
    IF atend(l) | lineno(l) ~= n DO error(41, "No such line")
    h!0, h!1 := n, l
  }
  curline, ptr := l, l + 3
  stepchk()
}

AND linearg() = VALOF                                  // a line number (token) or an expression
{ IF nextc() = tk_lineno DO { LET n = getlineno(ptr + 1); ptr := ptr + 4; RESULTIS n }
  RESULTIS intexpr()
}

// the line number token after THEN or ELSE, if there is one: go there
AND gotoifline() = VALOF
{ UNLESS nextc() = tk_lineno RESULTIS FALSE
  dogoto(getlineno(ptr + 1))
  RESULTIS TRUE
}

AND doif() BE
{ LET v = intexpr()
  IF nextc() = tk_then DO
  { ptr := ptr + 1
    IF nextc() = 13 & curline DO                       // THEN ends the line: a multi-line IF (BASIC V)
    { UNLESS v DO blockskip(b_ifelse)                  // false: on after its ELSE or ENDIF
      RETURN
    }
  }
  TEST v THEN gotoifline()
  ELSE                                                 // on at the line's ELSE, or its end
  { LET p, h, q = ptr, 0, FALSE
    TEST (page <= p < top | liblo <= p < libtop) & icache!((p & (icsize - 1)) * 2) = p THEN
      p := icache!((p & (icsize - 1)) * 2 + 1)         // (kept as varref's cache is)
    ELSE
    { LET c = 0%p
      UNTIL c = 13 | c = tk_else & ~q DO
      { IF c = '"' DO q := ~q
        IF c = tk_lineno & ~q DO p := p + 3
        p := p + 1
        c := 0%p
      }
      IF (page <= ptr < top | liblo <= ptr < libtop) DO
      { h := icache + (ptr & (icsize - 1)) * 2
        h!0, h!1 := ptr, p
      }
    }
    ptr := p
    IF 0%p = tk_else DO { ptr := p + 1; gotoifline() }
  }
}

AND numcell(a, kind) = kind = k_int -> a, a + 1        // where a numeric variable's value is

// ---------------------------------------------------------------- WHILE, CASE and multi-line IF (BASIC V)
AND linestart(p) = VALOF                              // is the token at p the first on its line?
{ LET q = curline + 3
  WHILE q < p & 0%q = ' ' DO q := q + 1
  RESULTIS q = p
}

AND tokv(p) = 0%p = tk_bv -> 256 + 0%(p + 1), 0%p   // the token (or character) at p

AND tokend(p) = VALOF                                 // after the token at p (a string whole; REM, DATA: the line's end)
{ LET c = 0%p
  IF c = '"' DO { p := p + 1; UNTIL 0%p = '"' | 0%p = 13 DO p := p + 1; RESULTIS 0%p = 13 -> p, p + 1 }
  IF c = tk_rem | c = tk_data DO { UNTIL 0%p = 13 DO p := p + 1; RESULTIS p }
  IF c = tk_lineno RESULTIS p + 4
  IF c = tk_bv RESULTIS p + 2
  RESULTIS c = 13 -> p, p + 1
}

AND lasttok(l) = VALOF                                // line l's last token (not a space), or 13
{ LET p, t = l + 3, 13
  UNTIL 0%p = 13 DO { UNLESS 0%p = ' ' DO t := tokv(p); p := tokend(p) }
  RESULTIS t
}

// From ptr, the end of the block being skipped: kind b_wend (the matching ENDWHILE, anywhere), b_ifelse (a
// line starting ELSE or ENDIF), b_endif (ENDIF), b_endcase (ENDCASE), b_when (a line starting WHEN, OTHERWISE
// or ENDCASE: for docase, which is left at the token). Nested blocks are counted: WHILE and ENDWHILE
// anywhere; an IF line ending THEN and a line starting ENDIF; a line ending OF and a line starting ENDCASE.
// ptr and curline are left after the token found (at it for b_when). Kept in bcache by where it started.
AND blockskip(kind) BE
{ LET k, h, d, l, p = ptr, 0, 0, curline, ptr
  IF (page <= k < top | liblo <= k < libtop) DO
  { h := bcache + ((k + kind) & (bcsize - 1)) * 3
    IF h!0 = k + kind DO { ptr, curline := h!1, h!2; RETURN }   // (k + kind: an ELSE's two searches apart)
  }
  UNLESS kind = b_wend DO p := l + 3 + 0%(l + 2) - 4  // the line's 13: the search starts at the next
  { LET found = 0
    TEST 0%p = 13 THEN
    { IF l = 0 DO blockerr(kind)
      l := l + linelen(l)
      IF atend(l) DO blockerr(kind)
      p := l + 3
      UNLESS kind = b_wend DO                         // a line: its first token, then its last
      { LET f, t = 0, 0
        WHILE 0%p = ' ' DO p := p + 1
        f := tokv(p)
        TEST kind = b_ifelse | kind = b_endif THEN
        { IF f = 256 + x_endif DO TEST d = 0 THEN found := tokend(p) ELSE d := d - 1
          IF f = tk_else & d = 0 & kind = b_ifelse DO found := tokend(p)
          IF ~found & lasttok(l) = tk_then DO d := d + 1
        }
        ELSE
        { IF f = 256 + x_endcase DO TEST d = 0 THEN found := tokend(p) ELSE d := d - 1
          IF (f = 256 + x_when | f = 256 + x_otherwise) & d = 0 & kind = b_when DO found := p
          IF found & kind = b_when & f = 256 + x_endcase DO found := p
          IF ~found & lasttok(l) = 256 + x_of DO d := d + 1
        }
        p := l + 3 + 0%(l + 2) - 4                    // on to the line's end
      }
    }
    ELSE
    { LET t = tokv(p)                                 // b_wend: each token
      IF t = 256 + x_while DO d := d + 1
      IF t = 256 + x_endwhile DO TEST d = 0 THEN found := tokend(p) ELSE d := d - 1
      p := tokend(p)
    }
    IF found DO
    { ptr, curline := found, l
      IF h DO h!0, h!1, h!2 := k + kind, found, l
      RETURN
    }
  } REPEAT
}

AND blockerr(kind) BE
{ IF kind = b_wend DO error(49, "Cannot find 'ENDWHILE' matching this 'WHILE'")
  IF kind = b_ifelse | kind = b_endif DO error(49, "Cannot find matching 'ENDIF' for this 'IF' or 'ELSE'")
  error(47, "Cannot find 'ENDCASE'")
}

AND dowhile() BE                                      // WHILE cond: the loop's entry kept, or skipped
{ LET p, l = ptr, curline
  TEST intexpr() THEN
  { IF whilesp >= maxwhile DO error(0, "Too many WHILEs")
    whilestk!(2 * whilesp), whilestk!(2 * whilesp + 1) := p, l
    whilesp := whilesp + 1
  }
  ELSE blockskip(b_wend)
}

AND doendwhile() BE                                   // the condition again: back into the loop, or on
{ LET p, l = ptr, curline
  IF whilesp = 0 DO error(46, "Not in a 'WHILE' loop")
  ptr, curline := whilestk!(2 * whilesp - 2), whilestk!(2 * whilesp - 1)
  UNLESS intexpr() DO { whilesp := whilesp - 1; ptr, curline := p, l }
}

AND docase() BE                                       // CASE v OF: the first WHEN that matches, else OTHERWISE
{ LET v = expr()
  LET t = etype                                       // (after: a LET's values come in any order)
  TEST t = t_str THEN { LET s = tmpstr(v%0); FOR i = 0 TO v%0 DO s%i := v%i; v := s }   // a copy: v may be a variable's
  ELSE IF t = t_real DO v := rcopy(v)
  UNLESS nextc() = tk_bv & 0%(ptr + 1) = x_of DO error(48, "'OF' missing")
  ptr := ptr + 2
  UNLESS nextc() = 13 DO error(16, "Syntax error")
  { blockskip(b_when)                                 // at the next WHEN, OTHERWISE or ENDCASE line
    IF 0%(ptr + 1) = x_endcase | 0%(ptr + 1) = x_otherwise DO { ptr := ptr + 2; RETURN }
    ptr := ptr + 2
    { LET w = expr()                                  // WHEN a, b...: does one match?
      IF compare(v, t, w) = 0 DO                        // run from after the values: at a colon, the next
      { WHILE nextc() = ',' DO { ptr := ptr + 1; expr() }   // line, or a statement straight after them, as
        RETURN                                          // R. T. Russell's allows (17/12/2026: it was skipped)
      }
      UNLESS nextc() = ',' BREAK
      ptr := ptr + 1
    } REPEAT
    ptr := curline + 3 + 0%(curline + 2) - 4          // no: on to the next WHEN
  } REPEAT
}


AND dofor() BE
{ LET kind, a, e, lim, step = 0, 0, 0, 0, 1
  LET lt, st, isreal = t_int, t_int, FALSE
  UNLESS isnamestart(nextc()) DO error(34, "FOR variable")
  a := varref(TRUE)
  kind := vkind
  UNLESS kind = k_int | kind = k_num DO error(34, "FOR variable")
  expect('=', 4, "Mistake")
  { LET v = expr()
    IF etype = t_str DO error(6, "Type mismatch")
    store(a, kind, v)
  }
  expect(tk_to, 36, "No TO")
  lim := expr(); lt := etype
  IF nextc() = tk_step DO { ptr := ptr + 1; step := expr(); st := etype }
  IF lt = t_str | st = t_str DO error(6, "Type mismatch")
  isreal := kind = k_num & (a!0 = t_real | lt = t_real | st = t_real)
  UNLESS isreal DO lim, step := iv(lim, lt), iv(step, st)
  FOR i = forsp - 1 TO 0 BY -1 IF forstk!(i * forsize) = a DO { forsp := i; BREAK }
  IF forsp >= maxfor DO error(35, "Too many FORs")
  e := forstk + forsp * forsize
  e!0, e!1, e!2, e!3, e!4, e!5, e!6 := a, kind, lim, step, ptr, curline, isreal
  IF isreal DO                                         // the variable, limit and step all reals
  { LET l, s = rv(lim, lt), rv(step, st)
    e!7, e!8, e!9, e!10 := l!0, l!1, s!0, s!1
    UNLESS a!0 = t_real DO { LET v = rint(a!1); a!0, a!1, a!2 := t_real, v!0, v!1 }
    e!3 := rsg(s) -> -1, 1
  }
  forsp := forsp + 1
}

AND donext() BE
{ { LET e, v, c = 0, 0, 0%ptr
    IF c = ' ' DO c := nextc()
    IF forsp = 0 DO error(32, "No FOR")
    IF (ctab!c & c_namestart) ~= 0 DO
    { LET a, i = 0, forsp - 1
      a := varref(FALSE)
      UNTIL i < 0 | forstk!(i * forsize) = a DO i := i - 1
      IF i < 0 | a = 0 DO error(33, "Can't match FOR")
      forsp := i + 1
    }
    e := forstk + (forsp - 1) * forsize
    TEST e!6 THEN
    { LET a = e!0
      LET r = radd(a + 1, e + 9, 0)
      a!1, a!2 := r!0, r!1
      v := rcmp(r, e + 7)                              // v and e!2 compared as the integers do
      e!2 := 0
    }
    ELSE
    { v := !numcell(e!0, e!1) + e!3
      !numcell(e!0, e!1) := v
    }
    IF e!3 >= 0 & v <= e!2 | e!3 < 0 & v >= e!2 DO
    { ptr, curline := e!4, e!5
      stepchk()
      RETURN
    }
    forsp := forsp - 1
    UNLESS nextc() = ',' RETURN
    ptr := ptr + 1
  } REPEAT
}

// SWAP a, b (17/12/2026, R. T. Russell's): two variables or array elements, or whole arrays (a(), b()), of
// one type change over; an integer and a real too, converted as if assigned. A string's or array's cells
// only point to it, so its length doesn't matter
// INSTALL name (30/12/2026), as R. T. Russell's later BASICs': a library's DEF PROCs and FNs, found by calls
// after the program's. The file (name, else name.bbc) is loaded as LOAD loads, in any of its formats, at a page
// above the variables (installing keeps clearvars and donew off the program), then moved to just below HIMEM,
// which is lowered past it. A library already installed (by name) isn't loaded again. NEW, LOAD and CHAIN drop
// them all. The immediate line (ibuf, which the loaders use) is kept.
AND doinstall() BE
{ LET s = strexpr()
  LET name = VEC 64
  LET dot, f = FALSE, 0
  FOR i = 0 TO s%0 DO name%i := s%i
  FOR i = 1 TO name%0 DO
  { IF name%i = '.' DO dot := TRUE
    IF name%i = '/' | name%i = '\' DO dot := FALSE
  }
  f := plat_open(name, FALSE)
  IF f = 0 & ~dot & name%0 < 250 DO                     // (no extension: .bbc as Russell's)
  { FOR i = 1 TO 4 DO name%(name%0 + i) := ".bbc"%i
    name%0 := name%0 + 4
    f := plat_open(name, FALSE)
  }
  UNLESS f DO error(214, "File not found")
  endstream(f)
  IF name%0 > 127 DO error(0, "Bad name")
  FOR i = 0 TO nlibs - 1 IF compstring(libnames + i * 32, name) = 0 RETURN
  IF nlibs >= maxlibs DO error(0, "Too many libraries")
  FOR i = 0 TO linewords - 1 DO libibuf!i := ibuf!i
  instpage, insttop, installing := page, top, TRUE
  page := (vartop + 64) * 4
  IF page + 1024 > himem * 4 DO error(0, "No room")
  0%page, 0%(page + 1) := #xFF, #xFF
  top := page + 2
  loadat(name, FALSE)
  { LET n = top - page                                 // the lines and their &FF &FF
    LET l = (himem * 4 - n) & -4
    IF l < page DO error(0, "No room")
    moveup(page, l, n)
    IF liblo = 0 DO libtop := himem * 4
    himem, liblo := l / 4, l
    libs!nlibs := l
    FOR i = 0 TO name%0 DO (libnames + nlibs * 32)%i := name%i
    nlibs := nlibs + 1
  }
  page, top, installing := instpage, insttop, FALSE
  FOR i = 0 TO linewords - 1 DO ibuf!i := libibuf!i
}

AND doswap() BE
{ LET a = swapref()
  LET k, arr = vkind, isarr
  LET b = 0
  comma()
  b := swapref()
  UNLESS arr = isarr & (k = vkind | ~arr & k ~= k_str & vkind ~= k_str) DO error(6, "Type mismatch")
  TEST k = vkind THEN
    FOR i = 0 TO (arr | k = k_int -> 0, k = k_str -> 1, 2) DO
    { LET t = a!i
      a!i := b!i
      b!i := t
    }
  ELSE
  { LET n, x, kb = 0, 0, vkind                         // A% and B: the integer first, then the real
    UNLESS k = k_int DO { LET t = a; a, b, k, kb := b, t, k_int, k_num }
    n := !a
    x := varvalue(b, kb)
    store(a, k, x)
    etype := t_int
    store(b, kb, n)
  }
}

// a variable of SWAP's at ptr: its cells, its kind in vkind; or for a whole array a(), isarr TRUE, the cell
// with its elements' address
AND swapref() = VALOF
{ LET p, e = 0, 0
  nextc()
  p := ptr
  vkind := getname()
  IF vkind & isarr & nextc() = ')' DO
  { ptr := ptr + 1
    e := findentry(nbuf, vkind, FALSE)
    UNLESS e & e!2 DO error(14, "Array")
    RESULTIS e + 2
  }
  ptr := p
  e := varref(TRUE)
  isarr := FALSE
  RESULTIS e
}

// WAIT n (16/12/2026, R. T. Russell's): n centiseconds; alone, about a frame (2)
AND dowait() BE
{ LET n = endofstmt(nextc()) -> 2, intexpr()
  LET t = plat_time()
  UNTIL plat_time() - t >= n DO escchk()
}

AND doon() BE                                          // ON ERROR, ON n GOTO/GOSUB
{ LET n, c, i = 0, 0, 1
  IF nextc() = tk_error DO
  { ptr := ptr + 1
    TEST nextc() = tk_off THEN onerrptr := 0
    ELSE onerrptr, onerrline := ptr, curline
    toeol()
    RETURN
  }
  IF nextc() = tk_time DO                              // ON TIME [LOCAL] ... : RETURN, ON TIME OFF (30/12/2026)
  { ptr := ptr + 1
    IF nextc() = tk_local DO
    { IF calldepth = 0 DO error(12, "Not LOCAL")
      ptr := ptr + 1
      pushlocal(@ontptr, k_int); pushlocal(@ontline, k_int)
    }
    TEST nextc() = tk_off THEN { ptr := ptr + 1; ontptr := 0 }
    ELSE
    { TEST curline = 0 THEN ontptr := 0                // (not from the prompt: that line goes)
      ELSE { ontptr, ontline := ptr, curline; ontnext := plat_time() + ontcs }
      toeol()
    }
    stepmask := ontptr -> 15, 255
    RETURN
  }
  IF endofstmt(nextc()) DO { plat_cursor(TRUE); RETURN }   // ON alone: the cursor shown (16/12/2026)
  n := intexpr()
  c := nextc()
  UNLESS c = tk_goto | c = tk_gosub DO error(39, "ON syntax")
  ptr := ptr + 1
  { LET target = linearg()
    IF i = n DO
    { IF c = tk_gosub DO                               // return to after the whole statement
      { LET q = FALSE
        UNTIL 0%ptr = 13 | ~q & (0%ptr = ':' | 0%ptr = tk_else) DO
        { IF 0%ptr = '"' DO q := ~q
          IF 0%ptr = tk_lineno & ~q DO ptr := ptr + 3
          ptr := ptr + 1
        }
        pushsub()
      }
      dogoto(target)
      RETURN
    }
    UNLESS nextc() = ',' DO
    { IF nextc() = tk_else DO { ptr := ptr + 1; gotoifline(); RETURN }
      error(40, "ON range")
    }
    ptr := ptr + 1
    i := i + 1
  } REPEAT
}

AND pushsub() BE
{ IF subsp >= maxsub DO error(37, "Too many GOSUBs")
  substk!(2 * subsp), substk!(2 * subsp + 1) := ptr, curline
  subsp := subsp + 1
}

// INPUT [LINE] ["prompt"[,;]] var, ...
AND doinput() BE
{ LET isline, wantq, i = FALSE, TRUE, 0         // i: the next character in lbuf (0: none read yet)
  IF nextc() = '#' DO { doinputfile(); RETURN }
  IF nextc() = tk_line DO { ptr := ptr + 1; isline := TRUE }
  { LET c = nextc()
    IF endofstmt(c) RETURN
    TEST c = ',' THEN { ptr := ptr + 1; wantq := TRUE }
    ELSE TEST c = ';' THEN { ptr := ptr + 1; wantq := FALSE }
    ELSE TEST c = tk_tab THEN { ptr := ptr + 1; dotab() }       // as PRINT's (09/12/2026; the Master's
    ELSE TEST c = tk_spc THEN { ptr := ptr + 1; dospc() }       // manual: INPUT TAB(x, y) A$)
    ELSE TEST c = '*'' THEN { ptr := ptr + 1; newl() }
    ELSE TEST c = '"' THEN
    { ptr := ptr + 1
      UNTIL 0%ptr = '"' | 0%ptr = 13 DO { out(0%ptr); ptr := ptr + 1 }
      IF 0%ptr = '"' DO ptr := ptr + 1
      wantq := TRUE
      IF nextc() = ';' DO { ptr := ptr + 1; wantq := FALSE }
    }
    ELSE
    { LET kind, a, s = 0, 0, 0
      a := varref(TRUE)
      kind := vkind
      IF i = 0 | i > lbuf%0 DO
      { IF wantq DO out('?')
        UNLESS rdline(0) DO error(17, "Escape")
        i := 1
      }
      TEST isline THEN { s := substr(lbuf, 1, lbuf%0); i := lbuf%0 + 1 }
      ELSE
      { LET j = 0
        WHILE i <= lbuf%0 & lbuf%i = ' ' DO i := i + 1
        j := i
        WHILE j <= lbuf%0 & lbuf%j ~= ',' DO j := j + 1
        s := substr(lbuf, i, j - i)
        i := j + 1
      }
      TEST kind = k_str THEN { etype := t_str; store(a, kind, s) }
      ELSE store(a, kind, valof(s))
      wantq := TRUE
    }
  } REPEAT
}

AND dolist() BE
{ LET a, b, l = 0, 32767, page
  LET n = readnum()
  IF n >= 0 DO a, b := n, n
  IF nextc() = ',' DO { ptr := ptr + 1; n := readnum(); b := (n >= 0 -> n, 32767) }
  UNTIL atend(l) DO
  { LET k = lineno(l)
    IF k > b BREAK
    IF k >= a DO { listline(l, TRUE); escchk() }
    l := l + linelen(l)
  }
}

AND dodelete() BE
{ LET a, b = readnum(), 0
  comma()
  b := readnum()
  IF a < 0 | b < 0 DO error(16, "Syntax error")
  { LET l = findline(a)
    UNTIL atend(l) | lineno(l) > b DO
    { LET k = linelen(l)
      movedown(l + k, l, top - l - k)
      top := top - k
    }
  }
  clearvars()
}

AND dorenumber() BE
{ LET start, step, n, l = 10, 10, 0, page
  LET a = readnum()
  IF a >= 0 DO start := a
  IF nextc() = ',' DO { ptr := ptr + 1; a := readnum(); IF a > 0 DO step := a }
  UNTIL atend(l) DO { n := n + 1; l := l + linelen(l) }
  IF n > 0 & start + (n - 1) * step > 32767 DO error(0, "Silly")
  l := page                                            // the references first, by the old numbers
  UNTIL atend(l) DO
  { LET p, q = l + 3, FALSE
    UNTIL 0%p = 13 DO
    { LET c = 0%p
      TEST c = '"' THEN q := ~q
      ELSE IF c = tk_rem | c = tk_data & ~q DO BREAK
      IF c = tk_lineno & ~q DO
      { LET old, k, m = getlineno(p + 1), page, 0
        UNTIL atend(k) | lineno(k) = old DO { m := m + 1; k := k + linelen(k) }
        TEST atend(k) THEN
        { writes("Failed at "); outs(numstr(start + numof(l) * step, FALSE)); newl() }
        ELSE putlineno(p + 1, start + m * step)
        p := p + 3
      }
      p := p + 1
    }
    l := l + linelen(l)
  }
  l, n := page, start
  UNTIL atend(l) DO
  { 0%l, 0%(l + 1) := n >> 8, n & 255
    n := n + step
    l := l + linelen(l)
  }
  clearvars()
}

AND numof(l) = VALOF                                   // the line l's place in the program, 0...
{ LET k, m = page, 0
  UNTIL k = l DO { m := m + 1; k := k + linelen(k) }
  RESULTIS m
}

AND doauto() BE
{ LET n, step = 10, 10
  LET a = readnum()
  IF a >= 0 DO n := a
  IF nextc() = ',' DO { ptr := ptr + 1; a := readnum(); IF a > 0 DO step := a }
  { LET s = numstr(n, FALSE)
    LET len = 0
    IF n > 32767 RETURN
    outnum5(n); out(' ')
    UNLESS readline() RETURN
    len := tokenise(lbuf, 1, ibuf * 4)
    insertline(n, ibuf * 4, len)
    n := n + step
  } REPEAT
}

// ---------------------------------------------------------------- the inline assembler
// [ ... ]: OPC7 code at P%, a word address (and O% with OPT 4), as ../../opc/opc7/opc7asm.py writes it:
// [pred.]mnemonic dst, src, imm (pred 1, 0, z, nz, c, nc, mi, pl), or the long forms' dst, imm20. Each word
// is pred<<28 | op<<24 | dst<<20 | src<<16 | imm. .label sets a variable to P%; OPT n (1 list, 2 errors,
// 4 store at O%); EQUD; EQUS (four characters a word, the last padded with 0s); \ or ; a comment.
AND assemble() BE
{ LET os = ontsub
  asmopt := 3
  ontsub := maxsub + 1                                 // (no ON TIME in the assembler's lines; an error clears it)
  { LET c = nextc()
    IF c = ']' DO { ptr := ptr + 1; BREAK }
    TEST c = ':' THEN ptr := ptr + 1
    ELSE TEST c = 13 THEN { UNLESS nextline() BREAK }   // (the immediate line: its end ends the assembly)
    ELSE asmstmt()
  } REPEAT
  ontsub := os
}

AND asmword(w) BE
{ LET p = statics!('P' - '@')
  TEST (asmopt & 4) ~= 0 THEN
  { LET o = statics!('O' - '@')
    !o := w
    statics!('O' - '@') := o + 1
  }
  ELSE !p := w
  statics!('P' - '@') := p + 1
}

AND asmname(v) = VALOF                                // a word of letters and digits into v (a string)
{ LET n, c = 0, 0%ptr
  WHILE (c & -256) = 0 & (isletter(c) | isdigit(c)) & n < 15 DO { n := n + 1; v%n := c; ptr := ptr + 1; c := 0%ptr }
  v%0 := n
  RESULTIS n
}

AND asmeq(v, s) = VALOF
{ UNLESS v%0 = s%0 RESULTIS FALSE
  FOR i = 1 TO s%0 UNLESS v%i = s%i RESULTIS FALSE
  RESULTIS TRUE
}

AND asmreg() = VALOF                                  // a register here (ptr moved past it), or -1
{ LET p, c, n = ptr, 0%ptr, 0
  IF c = 'r' & isdigit(0%(p + 1)) DO
  { p := p + 1
    WHILE isdigit(0%p) DO { n := n * 10 + 0%p - '0'; p := p + 1 }
    IF n > 15 | (ctab!(0%p) & c_alnum) ~= 0 | 0%p = '%' | 0%p = '$' RESULTIS -1
    ptr := p
    RESULTIS n
  }
  IF c = 'p' & 0%(p + 1) = 'c' & (ctab!(0%(p + 2)) & c_alnum) = 0 DO { ptr := p + 2; RESULTIS 15 }
  IF c = 'p' & 0%(p + 1) = 's' & 0%(p + 2) = 'r' & (ctab!(0%(p + 3)) & c_alnum) = 0 DO { ptr := p + 3; RESULTIS 0 }
  RESULTIS -1
}

AND asmval() = VALOF                                  // an expression's value (an undefined name: P% unless OPT 2)
{ LET v = 0
  asmsoft := (asmopt & 2) = 0
  v := intexpr()
  asmsoft := FALSE
  RESULTIS v
}

AND asmrange(ok) BE IF ~ok & (asmopt & 2) ~= 0 DO error(0, "Out of range")

AND asmstmt() BE
{ LET s, p0, c, w, n = ptr, statics!('P' - '@'), 0, 0, 0
  LET name = VEC 4
  IF 0%ptr = '.' DO                                   // a label
  { LET a = 0
    ptr := ptr + 1
    a := varref(TRUE)
    etype := t_int
    store(a, vkind, p0)
  }
  c := nextc()
  IF c = '\' | c = ';' DO { UNTIL 0%ptr = ':' | 0%ptr = 13 DO ptr := ptr + 1; asmlist(s, p0); RETURN }
  IF c = ':' | c = 13 | c = ']' DO { asmlist(s, p0); RETURN }
  UNLESS asmname(name) DO error(0, "Bad mnemonic")
  TEST asmeq(name, "OPT") THEN asmopt := intexpr()
  ELSE TEST asmeq(name, "EQUD") THEN
    { asmword(asmval()); UNLESS nextc() = ',' BREAK; ptr := ptr + 1 } REPEAT
  ELSE TEST asmeq(name, "EQUS") THEN
  { LET t = strexpr()
    FOR i = 0 TO t%0 / 4 DO
    { LET w = 0
      FOR j = 3 TO 0 BY -1 DO { LET k = 4 * i + j + 1; w := w << 8 | (k <= t%0 -> t%k, 0) }
      IF 4 * i < t%0 DO asmword(w)
    }
  }
  ELSE
  { LET pred, op, ops, d, sr, v, long = 0, -1, 0, 0, 0, 0, FALSE
    LET reg = VEC 2
    IF 0%ptr = '.' DO                                  // a predicate
    { LET pv = TABLE 0, 2, 4, 6, 8, 10, 12, 14
      LET pn = TABLE 0, 0, 0, 0, 0, 0, 0, 0
      pn!0, pn!1, pn!2, pn!3, pn!4, pn!5, pn!6, pn!7 := "1", "0", "z", "nz", "c", "nc", "mi", "pl"
      pred := -1
      FOR i = 0 TO 7 IF asmeq(name, pn!i) DO pred := pv!i
      IF pred < 0 DO error(0, "Bad predicate")
      ptr := ptr + 1
      UNLESS asmname(name) DO error(0, "Bad mnemonic")
    }
    { LET m = "mov movt xor and or not cmp sub add bperm ror lsr jsr asr rol - halt rti putpsr getpsr bext bdep scmp - out in sto ld ljsr lmov lsto lld "   // the opcodes in order: 0x0F and 0x17 free (mulstep, divstep until 20/12/2026)
      LET i, k = 1, 0
      WHILE i <= m%0 & op < 0 DO
      { LET j = 1
        WHILE j <= name%0 & m%(i + j - 1) = name%j DO j := j + 1
        IF j > name%0 & m%(i + name%0) = ' ' DO op := k
        UNTIL m%i = ' ' DO i := i + 1
        i, k := i + 1, k + 1
      }
    }
    IF op < 0 DO error(0, "Bad mnemonic")
    long := op >= 28
    c := nextc()
    UNLESS c = ':' | c = 13 | c = ']' | c = '\' | c = ';' DO
    { { LET r = 0
        IF ops = 3 DO error(16, "Syntax error")
        nextc()
        r := asmreg()
        TEST r >= 0 THEN reg!ops := r
        ELSE
        { UNLESS ops = 2 | (ops = 1 & long) DO error(0, "Register expected")
          v := asmval()
          reg!ops := -1
        }
        ops := ops + 1
        UNLESS nextc() = ',' BREAK
        ptr := ptr + 1
      } REPEAT
      IF ops = 3 & reg!2 >= 0 DO error(0, "Bad operand")   // (the third is a value: a register there is a mistake)
    }
    IF ops >= 1 DO d := reg!0
    IF ops >= 2 & reg!1 >= 0 DO sr := reg!1
    TEST long & ops = 2 & reg!1 < 0 THEN              // dst, imm20
    { TEST op = 29 & d ~= 15 THEN asmrange(-#x80000 <= v <= #x7FFFF) ELSE asmrange(-#x80000 <= v <= #xFFFFF)
      v := v & #xFFFFF
    }
    ELSE
    { UNLESS op = 1 | op = 9 | op = 24 | op = 25 DO asmrange(-#x8000 <= v <= #x7FFF)   // movt bperm out in: any 16 bits
      v := v & #xFFFF
    }
    asmword(pred << 28 | op << 24 | d << 20 | sr << 16 | v)
  }
  c := nextc()
  IF c = '\' | c = ';' DO UNTIL 0%ptr = ':' | 0%ptr = 13 DO ptr := ptr + 1
  UNLESS 0%ptr = ':' | 0%ptr = 13 | 0%ptr = ']' DO error(16, "Syntax error")
  asmlist(s, p0)
}

AND asmhex(v, n) BE FOR i = n - 1 TO 0 BY -1 DO out("0123456789ABCDEF"%((v >> (4 * i) & 15) + 1))

AND asmlist(s, p0) BE                                 // OPT 1: the address, the words (two a line), the text
{ LET p1, e = statics!('P' - '@'), ptr
  UNLESS (asmopt & 1) ~= 0 RETURN
  WHILE e > s & 0%(e - 1) = ' ' DO e := e - 1
  IF count DO newl()
  asmhex(p0, 5)
  FOR a = p0 TO p1 - 1 DO
  { LET w = (asmopt & 4) ~= 0 -> !(statics!('O' - '@') - (p1 - a)), !a
    IF a = p0 + 2 DO asmtext(s, e)
    IF a > p0 & (a - p0) REM 2 = 0 DO asmhex(a, 5)
    out(' '); asmhex(w, 8)
  }
  IF p1 - p0 <= 2 DO asmtext(s, e)
  IF count DO newl()
}

AND asmtext(s, e) BE                                  // the statement's text from column 25, then a new line
{ WHILE count < 25 DO out(' ')
  FOR p = s TO e - 1 DO
  { LET c = 0%p
    TEST c < #x80 THEN out(c) ELSE TEST kwname!c THEN outs(kwname!c) ELSE out('?')
  }
  newl()
}

AND dorun() BE
{ joinlines()                                          // (lines typed with \ too)
  clearvars()
  onerrptr := 0
  ontptr, ontsub, stepmask := 0, -1, 255
  IF atend(page) DO longjump(errlev, endlab)           // no program
  curline := page
  ptr := page + 3
}

AND doerror() BE                                       // ERROR n, "message" (BASIC V)
{ LET n, s = intexpr(), 0
  comma()
  s := strexpr()
  FOR i = 0 TO s%0 DO errbuf%i := s%i
  error(n, errbuf)
}


// ---------------------------------------------------------------- arrays and DATA
AND dodim() BE
{ { LET kind = 0
    UNLESS isnamestart(nextc()) DO error(10, "Bad DIM")
    kind := getname()
    TEST isarr THEN
    { LET dims = VEC 10
      LET e = findentry(nbuf, kind, TRUE)
      LET nd, n, size, b = 0, 1, 0, 0
      IF e!2 DO error(10, "Bad DIM")
      { LET d = intexpr()
        IF d < 0 | nd >= 10 DO error(10, "Bad DIM")
        IF d >= himem - vartop DO error(11, "DIM space")
        nd := nd + 1
        dims!nd := d + 1
        n := n * (d + 1)
        IF n >= himem - vartop DO error(11, "DIM space")
        UNLESS nextc() = ',' BREAK
        ptr := ptr + 1
      } REPEAT
      expect(')', 27, "Missing )")
      size := n * cellsize(kind)
      IF size >= himem - vartop DO error(11, "DIM space")
      b := varalloc(1 + nd + size)
      b!0 := nd
      FOR d = 1 TO nd DO b!d := dims!d
      FOR i = 1 + nd TO nd + size DO b!i := 0
      IF kind = k_num DO FOR i = 0 TO n - 1 DO b!(1 + nd + 3 * i) := t_int
      e!2 := b
    }
    ELSE                                               // DIM X% n: n+1 bytes, X% their address
    { LET a, n, v = 0, 0, 0
      IF kind = k_str DO error(10, "Bad DIM")
      vkind := kind
      a := findvar(TRUE)
      n := intexpr()
      IF n < -1 | n >= (himem - vartop) * 4 DO error(11, "DIM space")
      v := varalloc((n + 4) / 4 + 1)
      etype := t_int
      store(a, kind, v * 4)
    }
    UNLESS nextc() = ',' RETURN
    ptr := ptr + 1
  } REPEAT
}

// the start of the next DATA item (after a DATA token or a comma)
AND nextitem() = VALOF
{ TEST dataptr THEN
  { LET p = dataptr
    WHILE 0%p = ' ' DO p := p + 1
    IF 0%p = ',' RESULTIS p + 1
    dataline := dataline + linelen(dataline)           // this DATA's end: the next line's
  }
  ELSE IF dataline = 0 DO dataline := page
  UNTIL atend(dataline) DO
  { LET p, q = dataline + 3, FALSE
    UNTIL 0%p = 13 DO
    { LET c = 0%p
      p := p + 1
      TEST c = '"' THEN q := ~q
      ELSE UNLESS q DO
      { IF c = tk_lineno DO p := p + 3
        IF c = tk_data RESULTIS p
        IF c = tk_rem BREAK
      }
    }
    dataline := dataline + linelen(dataline)
  }
  error(42, "Out of DATA")
}

AND readitem() = VALOF                                 // the next DATA item as a string
{ LET p = nextitem()
  LET s, n = 0, 0
  WHILE 0%p = ' ' DO p := p + 1
  TEST 0%p = '"' THEN
  { LET q = p + 1
    { IF 0%q = 13 BREAK
      IF 0%q = '"' DO { UNLESS 0%(q + 1) = '"' BREAK; q := q + 1 }
      n, q := n + 1, q + 1
    } REPEAT
    s := tmpstr(n)
    q := p + 1
    FOR i = 1 TO n DO
    { IF 0%q = '"' DO q := q + 1
      s%i := 0%q
      q := q + 1
    }
    IF 0%q = '"' DO q := q + 1
    UNTIL 0%q = ',' | 0%q = 13 DO q := q + 1
    p := q
  }
  ELSE
  { LET q = p
    UNTIL 0%q = ',' | 0%q = 13 DO q := q + 1
    s := tmpstr(q - p)
    FOR i = 1 TO q - p DO s%i := 0%(p + i - 1)
    p := q
  }
  dataptr := p
  RESULTIS s
}

AND doread() BE
{ { LET a = varref(TRUE)
    LET kind = vkind
    LET s = readitem()
    TEST kind = k_str THEN { etype := t_str; store(a, kind, s) }
    ELSE store(a, kind, valof(s))
    UNLESS nextc() = ',' RETURN
    ptr := ptr + 1
  } REPEAT
}

AND dorestore() BE
{ TEST endofstmt(nextc()) THEN dataline := page
  ELSE
  { LET n = linearg()
    LET l = findline(n)
    IF atend(l) | lineno(l) ~= n DO error(41, "No such line")
    dataline := l
  }
  dataptr := 0
}

// ---------------------------------------------------------------- procedures and functions
// the DEF of the PROC or FN (t) named at ptr, found once and kept as a variable: the place after
// its name (e!2) and its line (e!3).
// A call in the program finds its entry once (09/12/2026): pcache keeps, by the name's place, the
// place after the name and the entry, as varref's cache does for variables (emptied by clearvars)
AND finddef(t) = VALOF
{ LET n, e, p0, h = 1, 0, ptr, 0
  IF (page <= p0 < top | liblo <= p0 < libtop) DO
  { h := pcache + (p0 & (pcsize - 1)) * 3
    IF h!0 = p0 DO { ptr := h!1; RESULTIS h!2 }
  }
  pbuf!1 := t
  WHILE isalnum(0%ptr) DO
  { IF n < maxname DO { n := n + 1; pbuf!n := 0%ptr }
    ptr := ptr + 1
  }
  pbuf!0 := n
  IF n = 1 DO error(30, "Bad call")
  e := findentry(pbuf, 0, FALSE)
  IF e DO
  { IF h DO h!0, h!1, h!2 := p0, ptr, e
    RESULTIS e
  }
  FOR lib = -1 TO nlibs - 1 DO                       // the program, then each library
  { LET l = lib < 0 -> page, libs!lib
    UNTIL atend(l) DO
    { LET p = l + 3
      WHILE 0%p = ' ' DO p := p + 1
      IF 0%p = tk_def DO
      { p := p + 1
        WHILE 0%p = ' ' DO p := p + 1
        IF 0%p = t DO
        { LET ok = TRUE
          FOR i = 2 TO n UNLESS 0%(p + i - 1) = pbuf!i DO { ok := FALSE; BREAK }
          IF ok & ~isalnum(0%(p + n)) DO
          { e := findentry(pbuf, 0, TRUE)
            e!2, e!3, e!4 := p + n, l, retparams(p + n)   // (e!4: the RETURN parameters)
            IF h DO h!0, h!1, h!2 := p0, ptr, e
            RESULTIS e
          }
        }
      }
      l := l + linelen(l)
    }
  }
  error(29, "No such FN/PROC")
}

AND pushlocal(a, kind) BE
{ LET l = localstk + lsp * localsize
  IF lsp >= maxlocal DO error(0, "No room")
  l!0, l!1, l!2, l!3, l!4 := a, kind, a!0, 0, 0
  UNLESS kind = k_int DO l!3 := a!1
  IF kind = k_num DO l!4 := a!2
  lsp := lsp + 1
  TEST kind = k_int THEN !a := 0
  ELSE TEST kind = k_num THEN a!0, a!1 := t_int, 0
  ELSE a!0, a!1 := 0, 0
}

AND poplocals(to) BE
  WHILE lsp > to DO
  { LET l = 0
    lsp := lsp - 1
    l := localstk + lsp * localsize
    { LET a, kind = l!0, l!1
      a!0 := l!2
      UNLESS kind = k_int DO a!1 := l!3
      IF kind = k_num DO a!2 := l!4
    }
  }

AND dolocal() BE
{ IF calldepth = 0 DO error(12, "Not LOCAL")
  { LET p, kind = ptr, 0
    kind := getname()
    TEST kind & isarr & nextc() = ')' THEN             // LOCAL a(): undimensioned until the PROC's DIM, and
    { LET e = findentry(nbuf, kind, TRUE)             // the array before it back at the end (30/12/2026)
      ptr := ptr + 1
      pushlocal(e + 2, k_int)
    }
    ELSE { LET a = 0; ptr := p; a := varref(TRUE); pushlocal(a, vkind) }
    UNLESS nextc() = ',' RETURN
    ptr := ptr + 1
  } REPEAT
}

// the DEF's parameters at p (after its name): a bit for each one marked RETURN
AND retparams(p) = VALOF
{ LET m, i, d = 0, 0, 0
  WHILE 0%p = ' ' DO p := p + 1
  UNLESS 0%p = '(' RESULTIS 0
  p := p + 1
  { WHILE 0%p = ' ' DO p := p + 1
    IF 0%p = tk_return & i < 32 DO m := m | 1 << i
    d := 0
    UNTIL 0%p = 13 | d = 0 & (0%p = ',' | 0%p = ')') DO
    { IF 0%p = '(' DO d := d + 1
      IF 0%p = ')' DO d := d - 1
      p := p + 1
    }
    UNLESS 0%p = ',' RESULTIS m
    p, i := p + 1, i + 1
  } REPEAT
}

// PROC or FN (t), ptr at its name: the arguments, then the body run until ENDPROC or =. A FN's value
AND callproc(t) = VALOF
{ LET args = VEC maxargs
  LET types = VEC maxargs
  LET raddr = VEC maxargs                              // RETURN parameters (30/12/2026): the caller's variable,
  LET rkind = VEC maxargs                              // its kind, and the parameter's cells and kind
  LET paddr = VEC maxargs
  LET pkind = VEC maxargs
  LET e = finddef(t)
  LET nargs, code, v, rmask = 0, 0, 0, e!4
  LET rptr, rline, ls, fs, rs, ss, tb, ws = 0, 0, lsp, forsp, repsp, subsp, tmpbase, whilesp
  IF 0%ptr = '(' DO
  { ptr := ptr + 1
    { IF nargs >= maxargs DO error(31, "Arguments")
      TEST (rmask >> nargs & 1) ~= 0 THEN              // a RETURN parameter's argument: a variable (made if new)
      { raddr!nargs := varref(TRUE)
        rkind!nargs := vkind
        args!nargs := varvalue(raddr!nargs, vkind)
      }
      ELSE args!nargs := expr()
      IF etype = t_real DO args!nargs := rcopy(args!nargs)   // not a variable's cells: PROCa(B, A)
      types!nargs := etype
      nargs := nargs + 1
      UNLESS nextc() = ',' BREAK
      ptr := ptr + 1
    } REPEAT
    expect(')', 27, "Missing )")
  }
  rptr, rline := ptr, curline
  ptr, curline := e!2, e!3
  tmpbase := tmptop                                    // the arguments' strings stay
  TEST nextc() = '(' THEN
  { LET i = 0
    ptr := ptr + 1
    { LET a = 0
      IF i >= nargs DO error(31, "Arguments")
      IF nextc() = tk_return DO ptr := ptr + 1
      a := varref(TRUE)
      paddr!i, pkind!i := a, vkind
      pushlocal(a, vkind)
      etype := types!i
      store(a, vkind, args!i)
      i := i + 1
      UNLESS nextc() = ',' BREAK
      ptr := ptr + 1
    } REPEAT
    expect(')', 27, "Missing )")
    IF i < nargs DO error(31, "Arguments")
  }
  ELSE IF nargs > 0 DO error(31, "Arguments")
  calldepth := calldepth + 1
  code := execute()
  calldepth := calldepth - 1
  IF code = 0 DO longjump(errlev, endlab)              // the program ended inside it
  IF t = tk_fn & code ~= 2 DO error(7, "No FN")
  IF t = tk_proc & code ~= 1 DO error(13, "No PROC")
  IF rmask DO                                          // the RETURN parameters' values, copied before the
  { LET fv, ft = fnval, fntype                          // locals go back
    FOR i = 0 TO nargs - 1 IF (rmask >> i & 1) ~= 0 DO
    { LET x = varvalue(paddr!i, pkind!i)
      TEST etype = t_real THEN x := rcopy(x)
      ELSE IF etype = t_str DO { LET c = tmpstr(x%0); FOR j = 1 TO x%0 DO c%j := x%j; x := c }
      args!i, types!i := x, etype
    }
    poplocals(ls)
    FOR i = 0 TO nargs - 1 IF (rmask >> i & 1) ~= 0 DO { etype := types!i; store(raddr!i, rkind!i, args!i) }
    fnval, fntype := fv, ft
  }
  poplocals(ls)
  forsp, repsp, subsp, whilesp := fs, rs, ss, ws
  tmpbase := tb
  ptr, curline := rptr, rline
  v := fnval
  etype := fntype
  IF t = tk_fn & etype = t_str DO                      // a copy: a LOCAL's string may be reused
  { LET s = tmpstr(v%0)
    FOR i = 1 TO v%0 DO s%i := v%i
    v := s
  }
  RESULTIS v
}

// ---------------------------------------------------------------- running
AND nextline() = VALOF                                 // to the next program line: FALSE at the end
{ LET l = 0
  IF curline = 0 RESULTIS FALSE
  l := curline + linelen(curline)
  IF atend(l) RESULTIS FALSE
  curline, ptr := l, l + 3
  stepchk()
  RESULTIS TRUE
}

// run statements from ptr: 0 when the immediate line or the program ends, 1 at ENDPROC, 2 at a FN's =
AND execute() = VALOF
{ LET c = 0
  { tmptop := tmpbase
    c := 0%ptr                                          // (nextc(), inline where it matters)
    IF c = ' ' DO c := nextc()
    TEST (ctab!c & c_namestart) ~= 0 THEN doassign()   // an assignment
    ELSE
    { ptr := ptr + 1
      SWITCHON c INTO
      { DEFAULT:
          IF c >= #x80 DO error(4, "Mistake")
          ptr := ptr - 1
          doassign()
          ENDCASE
        CASE ':': LOOP
        CASE 13: UNLESS nextline() RESULTIS 0
                 LOOP
        CASE tk_else:                                   // at a line's start: a multi-line IF's true part ends
          IF curline & linestart(ptr - 1) DO { blockskip(b_endif); LOOP }
          toeol(); LOOP
        CASE tk_bv:
        { LET x = 0%ptr
          ptr := ptr + 1
          SWITCHON x INTO
          { CASE x_while: dowhile(); LOOP
            CASE x_endwhile: doendwhile(); LOOP
            CASE x_case: docase(); LOOP
            CASE x_when: CASE x_otherwise: blockskip(b_endcase); LOOP   // the branch run has ended
            CASE x_endcase: CASE x_endif: LOOP
            CASE x_edit: doedit(); longjump(errlev, endlab)
            CASE x_wait: dowait(); ENDCASE
            CASE x_swap: doswap(); ENDCASE
            CASE x_install: doinstall(); ENDCASE
            DEFAULT: error(16, "Syntax error")
          }
          ENDCASE                                      // (WAIT's, SWAP's)
        }
        CASE tk_rem: CASE tk_data: CASE tk_def: CASE tk_trace:
          toeol(); LOOP
        CASE '**':                                      // a star command: the rest of the line
        { LET s, n = tmpstr(255), 0
          UNTIL 0%ptr = 13 DO { IF n < 255 DO { n := n + 1; s%n := 0%ptr }; ptr := ptr + 1 }
          s%0 := n
          star(s)
          LOOP
        }
        CASE tk_oscli: star(strexpr()); ENDCASE
        CASE tk_save: dosave(strexpr()); ENDCASE
        CASE tk_load: doload(strexpr()); longjump(errlev, endlab)
        CASE tk_chain: doload(strexpr()); dorun(); LOOP
        CASE tk_close:
        { LET c = 0
          expect('#', 45, "Missing #")
          c := intval(factor())
          TEST c = 0 THEN chcloseall() ELSE chclose(chan(c))
          ENDCASE
        }
        CASE tk_bput:
        { LET r, v = chanarg(), 0
          comma()
          v := expr()
          TEST etype = t_str THEN                       // a string, then a newline unless ; follows (BASIC V)
          { FOR i = 1 TO v%0 DO chbput(r, v%i)
            TEST nextc() = ';' THEN ptr := ptr + 1 ELSE chbput(r, 10)
          }
          ELSE chbput(r, intval(v))
          ENDCASE
        }
        CASE tk_ptr:
        { LET r = chanarg()
          expect('=', 4, "Mistake")
          chsetptr(r, intexpr())
          ENDCASE
        }
        CASE tk_let: doassign(); ENDCASE
        CASE tk_print: doprint(); ENDCASE
        CASE tk_dim: dodim(); ENDCASE
        CASE tk_read: doread(); ENDCASE
        CASE tk_restore: dorestore(); ENDCASE
        CASE tk_proc: callproc(tk_proc); ENDCASE
        CASE tk_local: dolocal(); ENDCASE
        CASE tk_endproc:
          IF calldepth = 0 DO error(13, "No PROC")
          RESULTIS 1
        CASE '=':
          IF calldepth = 0 DO error(4, "Mistake")
          fnval := expr()
          fntype := etype
          RESULTIS 2
        CASE tk_if: doif(); LOOP
        CASE tk_for: dofor(); ENDCASE
        CASE tk_next: donext(); ENDCASE
        CASE tk_repeat:
          IF repsp >= maxrep DO error(44, "Too many REPEATs")
          repstk!(2 * repsp), repstk!(2 * repsp + 1) := ptr, curline
          repsp := repsp + 1
          LOOP
        CASE tk_until:
        { LET v = intexpr()
          IF repsp = 0 DO error(43, "No REPEAT")
          TEST v = 0 THEN
          { ptr, curline := repstk!(2 * repsp - 2), repstk!(2 * repsp - 1)
            stepchk()
            LOOP
          }
          ELSE repsp := repsp - 1
          ENDCASE
        }
        CASE tk_goto: dogoto(linearg()); LOOP
        CASE tk_gosub:
        { LET n = linearg()
          pushsub()
          dogoto(n)
          LOOP
        }
        CASE tk_return:
          IF subsp = 0 DO error(38, "No GOSUB")
          subsp := subsp - 1
          ptr, curline := substk!(2 * subsp), substk!(2 * subsp + 1)
          IF subsp = ontsub DO { ontsub := -1; LOOP }   // (ON TIME's RETURN: to a statement's start)
          ENDCASE
        CASE tk_on: doon(); LOOP
        CASE tk_off: plat_cursor(FALSE); ENDCASE         // the cursor hidden (16/12/2026)
        CASE tk_end: longjump(errlev, endlab)
        CASE tk_stop: error(0, "STOP")
        CASE tk_quit: longjump(errlev, quitlab)
        CASE tk_cls: plat_cls(); count, prow, pcol := 0, 0, 0; ENDCASE
        CASE tk_mode: domode(intexpr()); ENDCASE
        CASE tk_page: expect('=', 4, "Mistake"); setpage(intexpr()); ENDCASE
        CASE tk_lomem: CASE tk_himem:                     // LOMEM= (the variables move: all are cleared), HIMEM=
        { LET w = 0
          expect('=', 4, "Mistake")
          w := (intexpr() + 3) / 4
          TEST c = tk_lomem THEN
          { IF w <= (top + 3) / 4 | w >= himem DO error(0, "Bad LOMEM")
            clearvars()
            lomem, vartop := w, w
          }
          ELSE
          { IF w <= vartop | w > memtop DO error(0, "Bad HIMEM")   // (09/12/2026: was maxvec's, less)
            himem := w
          }
          ENDCASE
        }
        CASE tk_clg: doclg(); ENDCASE
        CASE '[': assemble(); LOOP
        CASE tk_width: prwidth := intexpr(); ENDCASE
        CASE tk_call:
        { LET a = intexpr()
          IF nextc() = ',' DO error(0, "CALL parameters not supported")
          mcall(a)
          ENDCASE
        }
        CASE tk_sound: CASE tk_envelope:                  // no sound: the arguments are checked, nothing else
        { intexpr()
          UNLESS nextc() = ',' BREAK
          ptr := ptr + 1
        } REPEAT
        ENDCASE
        CASE tk_gcol: dogcol(); skiptint(); ENDCASE
        CASE tk_colour: docolour(); skiptint(); ENDCASE
        CASE tk_move: { LET x = intexpr(); comma(); gplot(4, x, intexpr()); ENDCASE }
        CASE tk_draw: { LET x = intexpr(); comma(); gplot(5, x, intexpr()); ENDCASE }
        CASE tk_plot:
        { LET k, x = intexpr(), 0
          comma(); x := intexpr(); comma()
          gplot(k, x, intexpr())
          ENDCASE
        }
        CASE tk_vdu: dovdu(); ENDCASE
        CASE tk_clear: clearvars(); ENDCASE
        CASE tk_report: outs(errmsg); ENDCASE
        CASE tk_input: doinput(); ENDCASE
        CASE tk_error: doerror(); ENDCASE
        CASE tk_time: IF 0%ptr = '$' DO { ptr := ptr + 1; expect('=', 4, "Mistake"); settime(strexpr()); ENDCASE }
                      expect('=', 4, "Mistake"); timeoff := plat_time() - intexpr(); ENDCASE
        CASE tk_mids: CASE tk_lefts: CASE tk_rights: dosubassign(c); ENDCASE
        CASE tk_list: dolist(); ENDCASE
        CASE tk_run: dorun(); LOOP
        CASE tk_new: donew(); longjump(errlev, endlab)
        CASE tk_old: doold(); longjump(errlev, endlab)
        CASE tk_delete: dodelete(); longjump(errlev, endlab)
        CASE tk_renumber: dorenumber(); longjump(errlev, endlab)
        CASE tk_auto: doauto(); longjump(errlev, endlab)
      }
    }
    { LET c = 0%ptr                                     // the statement's end
      IF c = ' ' DO c := nextc()
      TEST c = ':' THEN ptr := ptr + 1
      ELSE UNLESS c = 13 | c = tk_else DO error(16, "Syntax error")
    }
  } REPEAT
}

// ---------------------------------------------------------------- graphics (phase 5, 05/12/2026)
// BBC BASIC's: coordinates 0-1279 across and 0-1023 up the screen, whatever the mode, scaled to its
// pixels; the origin (VDU 29) added to absolute ones. The drawing is the ROM's (basicplat.h's plat_
// calls, devices.b's functions): the pen (GRA SET PEN) is GCOL's foreground colour and action, and
// PLOT's k & 3 chooses the pen (1), invert (2), or the background colour and action (3).
AND gfxinit() BE
{ LET v = VEC 4
  IF plat_modeinfo(plat_getmode(), v) DO gw, gh, hwinks, ncol := v!0, v!1, 1 << v!2, 1 << v!2
  gox, goy, gx, gy, gpx, gpy, vdu5 := 0, 0, 0, 0, 0, 0, FALSE
  fgcol, fgact, bgcol, bgact := white(), 0, 0, 0       // (the pen: reset by plat_init and MODE)
}
AND white() = ncol = 16 -> 7, ncol - 1                 // the BBC's default foreground: white

// VDU 5 (30/12/2026), as on the BBC Micro: text drawn at the graphics cursor, its top left, only the
// character's set pixels, in GCOL's colour and action; the cursor then a character on (to the next line at the
// right edge). The control codes move the graphics cursor; 12 is CLG and home, 127 a step back and the cell
// cleared. A character is 8 pixels square: gcw() and gch() BBC units across and down
AND tabxy(x, y) BE                                     // TAB(x, y) and VDU 31: with VDU 5, the cell's top left
{ TEST vdu5 THEN gx, gy := x * gcw(), 1023 - y * gch() ELSE plat_tab(x, y)
  count, pcol := x, x
}
AND gcw() = 1280 / (gw >> 3)
AND gch() = 1024 / (gh >> 3)
AND gchar(c) BE
{ LET cw, ch = gcw(), gch()
  TEST c >= 32 & c ~= 127 THEN
  { LET m = VEC 1
    LET px, py = pxx(gx), pxy(gy)
    plat_getchar(c, m)
    FOR r = 0 TO 7 DO
    { LET row = (m!(r >> 2) >> (24 - 8 * (r & 3))) & 255
      LET b = 7
      WHILE b >= 0 DO                                 // each run of set bits a rectangle
      { TEST (row >> b & 1) = 0 THEN b := b - 1 ELSE
        { LET s = b
          WHILE b >= 0 & (row >> b & 1) ~= 0 DO b := b - 1
          plat_rect(px + 7 - s, py + r, s - b, 1, 4)
        }
      }
    }
    gx := gx + cw
    IF gx > 1280 - cw DO gx, gy := 0, gy - ch
  }
  ELSE SWITCHON c INTO
  { CASE 8:   gx := gx - cw; ENDCASE
    CASE 9:   gx := gx + cw; ENDCASE
    CASE '*n': gx, gy := 0, gy - ch; ENDCASE                // (BASIC's newline: CR and LF)
    CASE 11:  gy := gy + ch; ENDCASE
    CASE '*c': gx := 0; ENDCASE
    CASE 12:  doclg(); gx, gy := 0, 1023; ENDCASE
    CASE 127: gx := gx - cw
              plat_pen(bgcol, bgact); plat_rect(pxx(gx), pxy(gy), 8, 8, 4); plat_pen(fgcol, fgact)
              ENDCASE
  }
}

AND fdiv(a, b) = a >= 0 -> a / b, -((b - 1 - a) / b)    // rounded down (b > 0)
AND pxx(x) = fdiv(x * gw, 1280)                        // a BBC x (the origin added) as a pixel's
AND pxy(y) = gh - 1 - fdiv(y * gh, 1024)

// MODE n (22/12/2026, ../doc/colour.md): the BBC Micro's numbers, each the nearest of the display's (ROM)
// modes, with the BBC's number of colours: 0 and 3 (80 columns, 2 colours) ROM mode 5, 1 (40 columns, 4)
// ROM 2, 2 (20 columns, 16) ROM 4, 4, 6 and 7 ROM 2 with 2 colours, 5 ROM 4 with 4; 8-15 ROM modes 0-7
// as they are (8: 512 x 256, 2 colours; BASIC starts in the CLI's mode, 13's on the ULX3S). A shadow mode
// (128 up) as its number less 128; any other, or one the build hasn't (all but 8 on the Tang Nano), ROM
// mode 0, which every build has
AND domode(n) BE
{ LET v = VEC 4
  LET m, nc = 0, 0
  n := n & 127
  TEST n < 8 THEN m, nc := (TABLE 5, 2, 4, 5, 2, 4, 2, 2)!n, (TABLE 2, 4, 16, 2, 2, 4, 2, 2)!n
  ELSE IF n < 16 DO m := n - 8
  UNLESS plat_modeinfo(m, v) DO { m, nc := 0, 0; UNLESS plat_modeinfo(m, v) DO error(25, "Bad MODE") }
  plat_setmode(m)
  TEST nc = 0 THEN crtcbase, crtcmod := 0, 0            // (the screen start: the BBC's, for VDU 23,0)
  ELSE crtcbase, crtcmod := (TABLE #x600, #x600, #x600, #x800, #xB00, #xB00, #xC00, #xF80)!n,
                            (TABLE 2560, 2560, 2560, 2048, 1280, 1280, 1024, 128)!n
  crtc12, crtc13 := crtcbase >> 8, crtcbase & 255
  plat_cursor(TRUE)                                     // as on the BBC Micro, a new mode shows the cursor
  count, prow, pcol := 0, 0, 0
  gfxinit()
  IF 0 < nc < hwinks DO                                 // fewer colours than the display's: its inks
  { ncol := nc                                          // show them in turn (see setink)
    defpal()
    fgcol := white(); plat_pen(fgcol, 0); plat_textpen(fgcol)
  }
}

// the BBC's palette for the mode: black and white; black, red, yellow, white; or the 16 physical colours
AND defpal() BE FOR l = 0 TO ncol - 1 DO
  setink(l, ncol = 16 -> l, ncol = 4 -> (TABLE 0, 1, 3, 7)!l, l = 0 -> 0, 7)

AND doclg() BE                                          // the screen in the background colour
{ plat_pen(bgcol, 0)
  plat_rect(0, 0, gw, gh, 4)
  plat_pen(fgcol, fgact)
}

AND dogcol() BE                                         // GCOL action, colour (or GCOL colour)
{ LET a, c = intexpr(), 0
  TEST nextc() = ',' THEN { ptr := ptr + 1; c := intexpr() } ELSE c, a := a, 0
  setgcol(a, c)
}
AND skiptint() BE                                      // TINT t after GCOL or COLOUR: ignored
  IF nextc() = 'T' & 0%(ptr + 1) = 'I' & 0%(ptr + 2) = 'N' & 0%(ptr + 3) = 'T' & ~isalnum(0%(ptr + 4)) DO
  { ptr := ptr + 4; intexpr() }                        // (BBC BASIC for Windows' and the Agon's)
AND setgcol(a, c) BE
  TEST (c & 128) ~= 0 THEN bgcol, bgact := c & (ncol - 1), a      // (a colour taken MOD the mode's
  ELSE { fgcol, fgact := c & (ncol - 1), a; plat_pen(fgcol, a) }  // colours, as on the BBC Micro)

// PLOT k, x, y: k & 4 absolute (else from the last point), k & 3 as above (0 a move), k >> 3 the
// shape: 0-3 a line from the last point (dotted ones solid; 8-15, BBC BASIC's "without its last
// point", draw it too), 8 a point, 10 a triangle (with the last two points), 12 a rectangle (from the
// last point's corner), 18 and 19 a circle's outline and its fill (the centre the last point, the
// point given on the circle), 24 and 25 an ellipse's (the centre the point before last, the last
// level with it on the ellipse, the point given its top: a slanted one, as the Master's and the
// GXR's; 11/12/2026). Other shapes only move.
AND gplot(k, x, y) BE
{ LET m, ax, ay = k & 3, gox + x, goy + y
  IF (k & 4) = 0 DO ax, ay := gx + x, gy + y
  UNLESS m = 0 DO
  { LET pm = m = 2 -> 2, 4
    IF m = 3 DO plat_pen(bgcol, bgact)
    SWITCHON k >> 3 INTO
    { CASE 0: CASE 1: CASE 2: CASE 3:
        plat_line(pxx(gx), pxy(gy), pxx(ax), pxy(ay), pm); ENDCASE
      CASE 8:
        plat_plot(pxx(ax), pxy(ay), pm); ENDCASE
      CASE 10:
      { LET v = VEC 5
        v!0, v!1, v!2, v!3 := pxx(gpx), pxy(gpy), pxx(gx), pxy(gy)
        v!4, v!5 := pxx(ax), pxy(ay)
        plat_tri(v, pm)
        ENDCASE
      }
      CASE 18: CASE 19:
      { LET dx, dy = ax - gx, ay - gy
        LET r = isqrt(dx * dx + dy * dy)
        gellipse(gx, gy, r, r, 0, (k >> 3) = 19, pm)
        ENDCASE
      }
      CASE 24: CASE 25:
        gellipse(gpx, gpy, gx - gpx, ay - gpy, ax - gpx, (k >> 3) = 25, pm); ENDCASE
      CASE 12:
      { LET x0, y0, x1, y1 = pxx(gx), pxy(gy), pxx(ax), pxy(ay)
        IF x0 > x1 DO { LET t = x0; x0 := x1; x1 := t }
        IF y0 > y1 DO { LET t = y0; y0 := y1; y1 := t }
        plat_rect(x0, y0, x1 - x0 + 1, y1 - y0 + 1, pm)
        ENDCASE
      }
      DEFAULT: ENDCASE
    }
    IF m = 3 DO plat_pen(fgcol, fgact)
  }
  gpx, gpy, gx, gy := gx, gy, ax, ay
}

// an ellipse centred at cx, cy (BBC units, the origin added): w its half-width along its centre line,
// its top sdy above that (below if negative) and s across. Row by row of pixels: a span each filled,
// else each row's ends joined to the last row's, and the top and bottom rows' spans
AND gellipse(cx, cy, w, sdy, s, fill, pm) BE
{ LET h = ABS sdy
  LET p0, p1 = pxy(cy + h), pxy(cy - h)
  LET l0, l1, ly = 0, 0, 0
  w := ABS w
  IF h = 0 DO { plat_line(pxx(cx - w), pxy(cy), pxx(cx + w), pxy(cy), pm); RETURN }
  IF fill DO { IF p0 < 0 DO p0 := 0; IF p1 > gh - 1 DO p1 := gh - 1 }
  FOR py = p0 TO p1 DO
  { LET dy = (2 * (gh - 1 - py) + 1) * 512 / gh - cy    // the row's middle, from the centre
    LET xc, half, a, b = 0, 0, 0, 0
    IF dy > h DO dy := h
    IF dy < -h DO dy := -h
    xc := cx + s * dy / sdy
    half := w * isqrt(h * h - dy * dy) / h
    a, b := pxx(xc - half), pxx(xc + half)
    TEST fill THEN plat_rect(a, py, b - a + 1, 1, pm)
    ELSE TEST py = p0 THEN plat_line(a, py, b, py, pm)
    ELSE
    { plat_line(l0, ly, a, py, pm)
      plat_line(l1, ly, b, py, pm)
      IF py = p1 DO plat_line(a, py, b, py, pm)
    }
    l0, l1, ly := a, b, py
  }
}

AND isqrt(n) = VALOF                                   // the integer square root, rounded down
{ LET r, b = 0, 1 << 30
  IF n <= 0 RESULTIS 0
  WHILE b > n DO b := b >> 2
  WHILE b DO
  { TEST n >= r + b THEN { n := n - r - b; r := (r >> 1) + b } ELSE r := r >> 1
    b := b >> 2
  }
  RESULTIS r
}

AND gpoint(x, y) = VALOF                                // POINT: the pixel's colour, -1 off the screen
{ LET px, py = pxx(gox + x), pxy(goy + y)
  IF px < 0 | px >= gw | py < 0 | py >= gh RESULTIS -1
  RESULTIS plat_point(px, py) & (ncol - 1)
}

// VDU: each item a byte (followed by ;, two: its low byte, then its high), to the VDU codes here: the
// characters are printed; 12 CLS, 16 CLG, 17 COLOUR, 18 GCOL, 19 the palette, 22 MODE, 23,1,n the text
// cursor (0 off, else on; 08/12/2026), 25 PLOT, 26 the origin reset, 29 the origin, 30 home, 31 TAB; the rest
// are taken with their parameters and ignored.
AND dovdu() BE
{ LET c = nextc()
  UNTIL c = ':' | c = 13 | c = tk_else DO
  { LET n = intexpr()
    c := nextc()
    vdu(n & 255)
    TEST c = ';' THEN { vdu((n >> 8) & 255); ptr := ptr + 1; c := nextc() }
    ELSE IF c = ',' DO { ptr := ptr + 1; c := nextc() }
  }
}

AND vdulen(c) = c = 1 | c = 17 | c = 22 -> 1, c = 18 | c = 31 -> 2, c = 28 | c = 29 -> 4,
                c = 19 | c = 25 -> 5, c = 24 -> 8, c = 23 -> 9, 0

AND vdu(b) BE
{ IF vduneed > 0 DO
  { vduq!vdui := b
    vdui := vdui + 1
    IF vdui = vduneed DO { vduneed := 0; vducmd() }
    RETURN
  }
  vducode, vdui, vduneed := b, 0, vdulen(b)
  IF vduneed = 0 DO vducmd()
}

AND w16(i) = VALOF { LET v = vduq!i | vduq!(i + 1) << 8; RESULTIS v >= 32768 -> v - 65536, v }

AND vducmd() BE SWITCHON vducode INTO
{ CASE 12: TEST vdu5 THEN gchar(12) ELSE plat_cls(); count, prow, pcol := 0, 0, 0; ENDCASE
  CASE 14: pagemode, prow := TRUE, 0; ENDCASE
  CASE 15: pagemode := FALSE; ENDCASE
  CASE 16: doclg(); ENDCASE
  CASE 17: textcol(vduq!0); ENDCASE
  CASE 18: setgcol(vduq!0, vduq!1); ENDCASE
  CASE 19: setpal(vduq!0, vduq!1, vduq!2, vduq!3, vduq!4); ENDCASE
  CASE 20: textcol(white()); textcol(128)               // the default colours and palette
           fgcol, fgact, bgcol, bgact := white(), 0, 0, 0; plat_pen(fgcol, 0)
           defpal(); ENDCASE
  CASE 22: domode(vduq!0); ENDCASE
  CASE 23: TEST vduq!0 = 0 THEN crtc(vduq!1, vduq!2)         // VDU 23,0,r,v: the 6845's register r
           ELSE TEST vduq!0 = 1 THEN plat_cursor(vduq!1 ~= 0)  // VDU 23,1,n: the cursor
           ELSE IF vduq!0 >= 32 DO                             // VDU 23,c,r0...r7: character c's shape,
             plat_charset(vduq!0, vduq!1 << 24 | vduq!2 << 16 | vduq!3 << 8 | vduq!4,   // a byte a row,
                          vduq!5 << 24 | vduq!6 << 16 | vduq!7 << 8 | vduq!8)       // top first
           ENDCASE                                             // (the others ignored)
  CASE 25: gplot(vduq!0, w16(1), w16(3)); ENDCASE
  CASE 26: gox, goy := 0, 0; ENDCASE
  CASE 29: gox, goy := w16(0), w16(2); ENDCASE
  CASE 4: CASE 5: vdu5 := vducode = 5; ENDCASE
  CASE 30: TEST vdu5 THEN gx, gy := 0, 1023 ELSE plat_tab(0, 0); count, pcol := 0, 0; ENDCASE
  CASE 31: tabxy(vduq!0, vduq!1); ENDCASE
  CASE 8: CASE 9: CASE 10: CASE 11: CASE 13: out(vducode); ENDCASE
  DEFAULT: IF vducode >= 32 DO out(vducode); ENDCASE
}

// VDU 23,0,r,v,0;0;0; (22/12/2026): the BBC Micro's write of v to its 6845's register r; registers 12 (the high
// six bits) and 13 (the low eight), the screen's start, are kept, the others ignored. The start counts the BBC's
// character cells: a byte of a line (8 / bits a pixel of the mode's colours: 2 pixels in MODE 2, 8 in MODE 0) by 8
// lines, from the mode's screen (&3000 / 8 in MODE 0-2, &4000 in 3, &5800 in 4 and 5, &6000 in 6, &7C00 in 7), and
// wraps in the BBC's screen size. Modes 8-15 count from the frame's start, without the wrap. It is the display's
// start (port &44, with the fine scroll for less than 8 pixels), taken at the next vertical blanking; MODE resets it.
// Memory past the screen's end is the next screen's (SCR SET SCREENS), not the screen's start as on the BBC
AND crtc(r, v) BE
{ LET o, cw, p = 0, 8, 0
  TEST r = 12 THEN crtc12 := crtcmod -> v & 63, v
  ELSE TEST r = 13 THEN crtc13 := v
  ELSE RETURN
  IF ncol = 4 DO cw := 4                               // a cell: a byte, its pixels (8 / bits a pixel)
  IF ncol = 16 DO cw := 2
  o := (crtc12 << 8 | crtc13) - crtcbase
  IF crtcmod DO { o := o REM crtcmod; IF o < 0 DO o := o + crtcmod }
  IF o < 0 DO o := 0
  p := o REM (gw / cw) * cw + o / (gw / cw) * 8 * gw   // the pixel at the top left, counting along the lines
  plat_dstart(p >> 3, p & 7)
}

// VDU 19, l, p, r, g, b: logical colour l (MOD the mode's colours) as BBC physical colour p (1 red, 2
// green, 4 blue; 8-15 flashing between p - 8 and its opposite), or with p 16 (RISC OS, BBC BASIC for
// Windows) or 255 (the Agon) as r, g, b (0-255; 11/12/2026); p 24 the border's colour, r, g, b (RISC
// OS's); other p ignored. 4 bits of each of red, green and blue (22/12/2026); the Tang Nano's display
// has the top one of each, and logical colours 0 and 1, its background and foreground
AND setpal(l, p, r, g, b) BE
{ LET rgb = (r >> 4) << 8 | (g >> 4) << 4 | b >> 4
  TEST p = 16 | p = 255 THEN plat_setink(l & (ncol - 1), rgb, rgb)
  ELSE TEST p = 24 THEN plat_border(rgb)
  ELSE IF 0 <= p <= 15 DO setink(l & (ncol - 1), p)
}
AND phys(p) = (p & 1) * #xF00 | (p >> 1 & 1) * #x0F0 | (p >> 2 & 1) * #x00F   // BBC colour 0-7 as 0xRGB
AND setink(l, p) BE                                    // logical colour l as BBC physical colour p (0-15)
{ LET c1, c2 = phys(p), p >= 8 -> phys(7 - (p & 7)), phys(p)
  WHILE l < hwinks DO { plat_setink(l, c1, c2); l := l + ncol }   // each ink showing l (fewer colours than
}                                                      // inks: ink i shows i MOD ncol, so invert and EOR show right)

// COLOUR c, VDU 17, c (16/12/2026; 22/12/2026): the text's colour, c MOD the mode's colours, or from 128
// its background's. The Tang Nano's display has one pair of colours for everything: there a background
// other than 0 makes the text inverse (CLS and scrolling too) and the foreground is ignored
AND textcol(c) BE TEST (c & 128) ~= 0 THEN plat_textpaper(c & (ncol - 1)) ELSE plat_textpen(c & (ncol - 1))

// COLOUR c; COLOUR l, p as VDU 19, l, p,
// 0, 0, 0 and COLOUR l, r, g, b as VDU 19, l, 16, r, g, b (BBC BASIC for Windows', the Agon's; 11/12/2026)
AND docolour() BE
{ LET l = intexpr()
  LET p, r, g = 0, 0, 0
  UNLESS nextc() = ',' DO { textcol(l); RETURN }
  ptr := ptr + 1
  p := intexpr()
  UNLESS nextc() = ',' DO { setpal(l, p, 0, 0, 0); RETURN }
  ptr := ptr + 1
  r := p
  g := intexpr()
  comma()
  setpal(l, 16, r, g, intexpr())
}

// ---------------------------------------------------------------- files (phase 4, 05/12/2026)
// A channel (1 to maxch) is a stream (basicplat.h's plat_open) and what BASIC knows of it: its place
// (PTR#), the length written (EXT#), a byte read ahead (for EOF#; -2: none), whether a BGET# has read
// past the end, and its name (to open it again, to move PTR# back). ch_write: FALSE read (OPENIN), TRUE
// written (OPENOUT), 2 both (OPENUP, 07/12/2026: PTR# moves by plat_seek, EOF# is PTR#>=EXT#). OPENOUT's
// file is made empty, then opened as OPENUP's (11/12/2026), so that, as on the BBC, it can be read and
// PTR# moved (the random access files of BBC BASIC's examples); a stream (UART:...) is written only.
AND chopen(name, write) = VALOF                        // the new channel's number, or 0
{ FOR c = 1 TO maxch DO
  { LET r = chans + (c - 1) * chsize
    UNLESS r!ch_scb DO
    { LET scb = plat_open(name, write)
      UNLESS scb RESULTIS 0
      IF write = TRUE & NOT isstream(name) DO          // OPENOUT: empty, then both ways
      { LET u = 0
        endstream(scb)
        u := plat_open(name, 2)
        TEST u THEN { scb, write := u, 3 } ELSE { scb := plat_open(name, TRUE); UNLESS scb RESULTIS 0 }
      }
      r!ch_scb, r!ch_write, r!ch_ptr, r!ch_ext, r!ch_peek, r!ch_eofrd := scb, write, 0, 0, -2, FALSE
      FOR i = 0 TO name%0 DO (r + ch_name)%i := name%i
      IF write = 3 DO r!ch_write := 2                  // (OPENOUT's, its length 0)
      IF write = 2 DO                                  // OPENUP: its length now
      { LET n = plat_ext(scb)
        IF n < 0 DO                                    // not known (cintsys): counted, on a stream of its own
        { LET s, old = plat_open(name, FALSE), input()
          n := 0
          IF s DO { selectinput(s); UNTIL plat_rdbyte() = endstreamch DO n := n + 1; endstream(s); selectinput(old) }
        }
        r!ch_ext := n
      }
      RESULTIS c
    }
  }
  error(192, "Too many open files")
  RESULTIS 0
}

AND isstream(name) = VALOF                             // a stream's name (UART:...), not a file's
{ FOR i = 1 TO name%0 IF name%i = ':' RESULTIS TRUE
  RESULTIS FALSE
}

AND chan(c) = VALOF                                    // channel c's record
{ LET r = chans + (c - 1) * chsize
  UNLESS 1 <= c <= maxch & r!ch_scb DO error(222, "Channel")
  RESULTIS r
}

AND chanarg() = VALOF                                  // #c
{ expect('#', 45, "Missing #")
  RESULTIS chan(intval(factor()))
}

AND chclose(r) BE { endstream(r!ch_scb); r!ch_scb := 0 }

AND chcloseall() BE FOR c = 1 TO maxch DO
{ LET r = chans + (c - 1) * chsize
  IF r!ch_scb DO chclose(r)
}

AND chrd(r) = VALOF                                    // the next byte, or endstreamch at the end
{ LET c = r!ch_peek
  IF r!ch_write = TRUE DO error(0, "Not open for reading")
  TEST c = -2 THEN
  { LET old = input()
    selectinput(r!ch_scb)
    c := plat_rdbyte()
    selectinput(old)
  }
  ELSE r!ch_peek := -2
  TEST c = endstreamch THEN { UNLESS r!ch_write DO r!ch_peek := c } ELSE r!ch_ptr := r!ch_ptr + 1
  RESULTIS c
}

AND chrdx(r) = VALOF                                   // the same, but its end an error
{ LET c = chrd(r)
  IF c = endstreamch DO error(223, "Eof")
  RESULTIS c
}

AND chbget(r) = VALOF                                  // BBC BASIC's: &FE at the end, then an error
{ LET c = chrd(r)
  UNLESS c = endstreamch RESULTIS c
  IF r!ch_eofrd DO error(223, "Eof")
  r!ch_eofrd := TRUE
  RESULTIS 254
}

AND cheof(r) = VALOF
{ IF r!ch_write = TRUE RESULTIS TRUE
  IF r!ch_write RESULTIS r!ch_ptr >= r!ch_ext -> TRUE, FALSE
  IF r!ch_peek = -2 DO { r!ch_peek := chrd(r); UNLESS r!ch_peek = endstreamch DO r!ch_ptr := r!ch_ptr - 1 }
  RESULTIS r!ch_peek = endstreamch -> TRUE, FALSE
}

AND chbput(r, b) BE
{ LET old = output()
  UNLESS r!ch_write DO error(0, "Not open for writing")
  selectoutput(r!ch_scb)
  wrch(b & 255)
  selectoutput(old)
  r!ch_ptr := r!ch_ptr + 1
  IF r!ch_ptr > r!ch_ext DO r!ch_ext := r!ch_ptr
}

AND chreopen(r) BE                                     // a file being read, from its start again
{ endstream(r!ch_scb)
  r!ch_scb := plat_open(r + ch_name, FALSE)
  UNLESS r!ch_scb DO error(214, "File not found")
  r!ch_ptr, r!ch_peek, r!ch_eofrd := 0, -2, FALSE
}

AND chsetptr(r, n) BE
{ IF r!ch_write = 2 DO                                 // OPENUP's and OPENOUT's: anywhere; past EXT#, the
  { IF n < 0 DO n := 0                                 // file made longer with zeros (11/12/2026)
    IF n > r!ch_ext DO
    { LET old = output()
      UNLESS plat_seek(r!ch_scb, r!ch_ext) DO error(0, "PTR# failed")
      selectoutput(r!ch_scb)
      FOR i = r!ch_ext + 1 TO n DO wrch(0)
      selectoutput(old)
      r!ch_ext := n
    }
    UNLESS plat_seek(r!ch_scb, n) DO error(0, "PTR# failed")
    r!ch_ptr, r!ch_peek, r!ch_eofrd := n, -2, FALSE
    RETURN
  }
  IF r!ch_write DO
  { UNLESS n = r!ch_ptr DO error(0, "PTR# can't move when writing")
    RETURN
  }
  IF n < r!ch_ptr DO chreopen(r)
  r!ch_eofrd := FALSE
  WHILE r!ch_ptr < n DO IF chrd(r) = endstreamch BREAK
}

AND chext(r) = VALOF
{ LET n, p = 0, r!ch_ptr
  IF r!ch_write RESULTIS r!ch_ext
  n := plat_ext(r!ch_scb)
  IF n >= 0 RESULTIS n
  chreopen(r)                                          // not known (cintsys): read to the end, then back
  n := 0
  UNTIL chrd(r) = endstreamch DO n := n + 1
  chsetptr(r, p)
  RESULTIS n
}

// PRINT#: each item as BBC BASIC writes it: a number &40 and its 4 bytes, high first; a string 0, its
// length and its characters, last first
AND doprintfile() BE
{ LET r = chanarg()
  { LET c = nextc()
    IF endofstmt(c) RETURN
    TEST c = ',' | c = ';' THEN ptr := ptr + 1
    ELSE
    { LET v = expr()
      TEST etype = t_str THEN
      { chbput(r, 0); chbput(r, v%0)
        FOR i = v%0 TO 1 BY -1 DO chbput(r, v%i)
      }
      ELSE TEST etype = t_real THEN                    // &FF, the mantissa (sign in its top bit) low byte
      { LET m = v!0 = 0 -> 0, v!0 & ~signbit | rsg(v) << 31   // first, then the exponent + 128
        chbput(r, #xFF)
        FOR s = 0 TO 24 BY 8 DO chbput(r, m >> s)
        chbput(r, v!0 = 0 -> 0, rex(v) + 128)
      }
      ELSE
      { v := intval(v)
        chbput(r, #x40)
        FOR s = 24 TO 0 BY -8 DO chbput(r, v >> s)
      }
    }
  } REPEAT
}

AND doinputfile() BE
{ LET r = chanarg()
  { LET c = nextc()
    IF endofstmt(c) RETURN
    TEST c = ',' | c = ';' THEN ptr := ptr + 1
    ELSE
    { LET a = varref(TRUE)
      LET kind = vkind
      LET t = chrdx(r)
      TEST t = 0 THEN
      { LET n = chrdx(r)
        LET s = tmpstr(n)
        FOR i = n TO 1 BY -1 DO s%i := chrdx(r)
        UNLESS kind = k_str DO error(6, "Type mismatch")
        etype := t_str
        store(a, kind, s)
      }
      ELSE TEST t = #x40 THEN
      { LET v = 0
        FOR i = 1 TO 4 DO v := v << 8 | chrdx(r)
        IF kind = k_str DO error(6, "Type mismatch")
        etype := t_int
        store(a, kind, v)
      }
      ELSE TEST t = #xFF THEN
      { LET m, x = 0, 0
        FOR s = 0 TO 24 BY 8 DO m := m | chrdx(r) << s
        x := chrdx(r)
        IF kind = k_str DO error(6, "Type mismatch")
        rm, re, rs := x = 0 -> 0, m | signbit, x - 128, m >> 31
        store(a, kind, mkreal())
      }
      ELSE error(0, "Bad data")
    }
  } REPEAT
}

// SAVE: the program as text, as LIST shows it but for the line numbers' padding
// SAVE: the program as text; to a name ending .BBC, tokenised as the BBC Micro's BASIC II (11/12/2026)
AND dosave(name) BE
{ LET l, old, oc, t0 = page, output(), count, tmptop
  LET bbc = isbbcname(name)
  IF bbc DO bbccheck()                                 // before the file is opened
  savescb := plat_open(name, TRUE)
  UNLESS savescb DO error(0, "Can't open the file")
  selectoutput(savescb)
  IF bbc DO wrch(13)
  UNTIL atend(l) DO
  { TEST bbc THEN bbcline(l) ELSE listline(l, FALSE)
    tmptop := t0
    l := l + linelen(l)
  }
  IF bbc DO wrch(#xFF)
  selectoutput(old)
  endstream(savescb)
  savescb := 0
  count := oc
}

AND isbbcname(s) = VALOF
{ LET n = s%0
  RESULTIS n >= 4 & s%(n - 3) = '.' & capitalch(s%(n - 2)) = 'B' & capitalch(s%(n - 1)) = 'B' &
           capitalch(s%n) = 'C'
}

// The BBC's tokens are ours but for two things. PTR, PAGE, TIME, LOMEM and HIMEM at a statement's start
// (assigned) are &CF-&D3 there, &8F-&93 (ours, both ways) elsewhere; and BASIC II hasn't this BASIC's
// BASIC V keywords (tk_bv and a byte: WHILE, CASE, ENDIF, EDIT...) or QUIT. bbcscan walks line l's
// text, outside strings and before REM or DATA, calling f(p, start) at each token (start TRUE at a
// statement's start: after the line's start, a colon, THEN or ELSE, as the tokeniser has it)
AND bbcscan(l, f) BE
{ LET p, e, q, start = l + 3, l + linelen(l) - 1, FALSE, TRUE
  WHILE p < e DO
  { LET c = 0%p
    TEST q THEN { IF c = '"' DO q := FALSE }
    ELSE TEST c = '"' THEN q, start := TRUE, FALSE
    ELSE TEST c = tk_lineno THEN { p := p + 3; start := FALSE }
    ELSE
    { IF c >= #x80 DO f(p, start)
      IF c = tk_rem | c = tk_data BREAK
      UNLESS c = ' ' DO start := c = ':' | c = tk_then | c = tk_else
    }
    p := p + 1
  }
}

AND bbccheck() BE
{ LET l, c = page, curline
  UNTIL atend(l) DO { curline := l; bbcscan(l, bbcbad); l := l + linelen(l) }   // (curline: the error's line)
  curline := c
}

AND bbcbad(p, start) BE IF 0%p = tk_bv | 0%p = tk_quit DO error(0, "Not BBC BASIC II")

// line l, as the BBC has it in memory and files: its number, length and tokens, then the 13 that
// starts the next line (the BBC's length counts that 13, as ours counts the 13 at the end). The
// statement forms are made the BBC's in place, and put back after
AND bbcline(l) BE
{ bbcscan(l, bbcmark)
  FOR i = 0 TO linelen(l) - 1 DO wrch(0%(l + i))
  bbcscan(l, bbcunmark)
}

AND bbcmark(p, start) BE IF start & tk_ptr <= 0%p <= tk_himem DO 0%p := 0%p + #x40

// LOAD (and CHAIN): a program as text, or tokenised (11/12/2026), in either of BBC BASIC's formats:
// the BBC Micro's (Acorn's 6502 BASIC: 13, then each line's number high and low, its length and tokens
// then 13 ...; &FF at the end) or R. T. Russell's (BBC BASIC for Z80, CP/M, Windows, the Agon: each
// line's length, number low and high, tokens, 13; a 0 length at the end, padding after it). Both
// lengths count the same bytes as ours. The file is read whole into the program's memory and tried as
// each, as a line's lengths must lead to the next line and the end; else it is read again as text. A
// text line without a number follows the one before it; lines may end with LF, CR or both
AND doload(name) BE loadat(name, TRUE)

// the file's program at page (new: the old one gone first; INSTALL's is made where page was set)
AND loadat(name, new) BE
{ LET old, n, room = input(), 0, 0
  loadscb := plat_open(name, FALSE)
  UNLESS loadscb DO error(214, "File not found")
  IF new DO { donew(); curline := 0 }
  room := himem * 4 - page - 256
  selectinput(loadscb)
  { LET c = plat_rdbyte()
    IF c = endstreamch BREAK
    IF n >= room DO { n := -1; BREAK }                 // too big for tokens: text, or No room as text
    0%(page + n) := c
    n := n + 1
  } REPEAT
  selectinput(old)
  endstream(loadscb)
  loadscb := 0
  TEST n > 0 & (acornprog(n) | z80prog(n)) THEN joinlines()
  ELSE
  { 0%page, 0%(page + 1) := #xFF, #xFF                 // as text, from the start
    top := page + 2
    loadscb := plat_open(name, FALSE)
    UNLESS loadscb DO error(214, "File not found")
    textload(old)
    joinlines()
  }
}

// Russell's line continuation (30/12/2026): a line ending in \ (outside strings, REM, DATA and assembler)
// whose next line starts with \ is one line with it, joined here as the program is loaded or run: the second
// line's number goes, and LIST and SAVE show them joined
AND joinlines() BE
{ LET l, inasm = page, FALSE
  UNTIL atend(l) DO
  { LET k = linelen(l)
    LET n = l + k
    LET e, q, x = k - 2, FALSE, FALSE
    FOR i = 3 TO k - 2 DO
    { LET c = 0%(l + i)
      TEST c = '"' THEN q := ~q
      ELSE UNLESS q DO
      { IF c = tk_rem | c = tk_data DO x := TRUE
        IF c = '[' DO inasm := TRUE
        IF c = ']' DO inasm := FALSE
      }
    }
    WHILE e >= 3 & 0%(l + e) = ' ' DO e := e - 1
    TEST ~q & ~x & ~inasm & e >= 3 & 0%(l + e) = 92 & ~atend(n) THEN
    { LET j, m = 3, linelen(n)
      WHILE j < m - 1 & 0%(n + j) = ' ' DO j := j + 1
      TEST 0%(n + j) = 92 THEN
      { LET len = e + (m - j - 1)                      // line 1 to before its \, line 2 after its \, and 13
        IF len > 255 DO error(0, "Line too long")
        movedown(n + j + 1, l + e, top - (n + j + 1))
        top := top - (n + j + 1 - (l + e))
        0%(l + 2) := len
      }
      ELSE l := n
    }
    ELSE l := n
  }
}

// the n bytes at page as the BBC Micro's tokenised program, made ours: FALSE if they aren't one
AND acornprog(n) = VALOF
{ LET p, e, last = page + 1, page + n, -1
  UNLESS 0%page = 13 RESULTIS FALSE
  { IF p >= e RESULTIS FALSE
    IF 0%p = #xFF BREAK
    IF p + 3 > e RESULTIS FALSE
    { LET k, ln = 0%(p + 2), 0%p << 8 | 0%(p + 1)
      IF k < 4 | 0%p > #x7F | ln <= last | p + k > e RESULTIS FALSE
      UNLESS 0%(p + k - 1) = 13 RESULTIS FALSE
      last, p := ln, p + k
    }
  } REPEAT
  movedown(page + 1, page, p - page)                   // the lines and the &FF, without the first 13
  RESULTIS tokprog(p - 1)
}

// the same, as Russell's. His later BASICs (for Windows, SDL, the console) have lines without numbers,
// stored as 0 (16/12/2026: the file was taken as text): such a line is given the one before's + 1
AND z80prog(n) = VALOF
{ LET p, e, last = page, page + n, -1
  { IF p >= e RESULTIS FALSE
    IF 0%p = 0 BREAK
    IF p + 3 > e RESULTIS FALSE
    { LET k = 0%p
      IF k < 4 | 0%(p + 2) > #x7F | p + k > e RESULTIS FALSE
      UNLESS 0%(p + k - 1) = 13 RESULTIS FALSE
      p := p + k
    }
  } REPEAT
  IF p = page RESULTIS FALSE
  { LET q = page                                       // each line's first three bytes in our order
    UNTIL q = p DO
    { LET k, ln = 0%q, 0%(q + 2) << 8 | 0%(q + 1)
      IF ln = 0 DO                                     // (a first line 0 stays 0 if numbered ones follow)
        ln := last < 0 & 0%(q + k) ~= 0 & (0%(q + k + 1) | 0%(q + k + 2)) ~= 0 -> 0,
              last < 0 -> 1, last + 1
      IF ln <= last | ln > 32767 DO { donew(); error(0, "Bad line numbers") }
      0%q, 0%(q + 1), 0%(q + 2) := ln >> 8, ln & 255, k
      last, q := ln, q + k
    }
  }
  RESULTIS newtokens(p)
}

// Russell's program at page, to p, its line numbers in our order: his later BASICs' keywords made ours
// (16/12/2026), and the statement forms. They are single bytes, 1-16 and &C6-&CE (our commands', which
// aren't in programs): each becomes our token, or the word itself if we haven't it. As lines may grow,
// the program is moved to the top of the memory, and made again at page a line at a time
AND newtokens(p) = VALOF
{ LET d, s, e, b = page, 0, himem * 4 - 256, ibuf * 4
  s := e - (p - page)
  moveup(page, s, p - page)
  UNTIL s = e DO
  { LET k, i, o, q = linelen(s), 3, 3, FALSE
    bbcscan(s, bbcunmark)
    0%b, 0%(b + 1) := 0%s, 0%(s + 1)
    WHILE i < k DO
    { LET c = 0%(s + i)
      LET w = q | c = 13 -> 0, newword(c)
      IF o > 240 & o + k - i > 255 DO { donew(); error(0, "Line too long") }
      TEST w THEN
      { LET t = -1
        FOR j = 0 TO nkw - 1 IF compstring(kwname!(kwlist!j), w) = 0 DO t := kwlist!j
        TEST t < 0 THEN FOR j = 1 TO w%0 DO { 0%(b + o) := w%j; o := o + 1 }
        ELSE { IF t > 255 DO { 0%(b + o) := tk_bv; o := o + 1 }
               0%(b + o) := t & 255
               o := o + 1
             }
        i := i + 1
      }
      ELSE
      { LET m = ~q & c = tk_lineno -> 4, 1              // (a line number's bytes as they are)
        IF ~q & (c = tk_rem | c = tk_data) DO m := k - i
        IF c = '"' DO q := ~q
        FOR j = 0 TO m - 1 DO 0%(b + o + j) := 0%(s + i + j)
        i, o := i + m, o + m
      }
    }
    IF o > 255 DO { donew(); error(0, "Line too long") }
    s := s + k
    IF d + o > s DO { donew(); error(0, "No room") }
    0%(b + 2) := o
    movedown(b, d, o)
    d := d + o
  }
  0%d, 0%(d + 1) := #xFF, #xFF
  top := d + 2
  clearvars()
  RESULTIS TRUE
}

// the word Russell's later BASICs' token c is, or 0
AND newword(c) = VALOF SWITCHON c INTO
{ DEFAULT: RESULTIS 0
  CASE 1:  RESULTIS "CIRCLE"
  CASE 2:  RESULTIS "ELLIPSE"
  CASE 3:  RESULTIS "FILL"
  CASE 4:  RESULTIS "MOUSE"
  CASE 5:  RESULTIS "ORIGIN"
  CASE 6:  RESULTIS "QUIT"
  CASE 7:  RESULTIS "RECTANGLE"
  CASE 8:  RESULTIS "SWAP"
  CASE 9:  RESULTIS "SYS"
  CASE 10: RESULTIS "TINT"
  CASE 11: RESULTIS "WAIT"
  CASE 12: RESULTIS "INSTALL"
  CASE 14: RESULTIS "PRIVATE"
  CASE 15: RESULTIS "BY"
  CASE 16: RESULTIS "EXIT"
  CASE #xC6: RESULTIS "SUM"
  CASE #xC7: RESULTIS "WHILE"
  CASE #xC8: RESULTIS "CASE"
  CASE #xC9: RESULTIS "WHEN"
  CASE #xCA: RESULTIS "OF"
  CASE #xCB: RESULTIS "ENDCASE"
  CASE #xCC: RESULTIS "OTHERWISE"
  CASE #xCD: RESULTIS "ENDIF"
  CASE #xCE: RESULTIS "ENDWHILE"
}

// a tokenised program's lines at page, to p: ended, and the statement forms made ours
AND tokprog(p) = VALOF
{ LET l = page
  0%p, 0%(p + 1) := #xFF, #xFF
  top := p + 2
  UNTIL atend(l) DO { bbcscan(l, bbcunmark); l := l + linelen(l) }
  clearvars()
  RESULTIS TRUE
}

AND bbcunmark(p, start) BE IF #xCF <= 0%p <= #xD3 DO 0%p := 0%p - #x40

AND textload(old) BE
{ LET n, ch, t0, cr = 0, 0, tmptop, FALSE
  { LET k = 0
    selectinput(loadscb)
    { ch := rdch()
      IF ch = '*n' & k = 0 & cr DO { cr := FALSE; LOOP }   // CR LF: one line end
      cr := FALSE
      IF ch = endstreamch | ch = '*n' BREAK
      IF ch = '*c' DO { cr := TRUE; BREAK }
      IF ch = 9 DO ch := ' '
      IF k >= 250 DO { selectinput(old); error(0, "Line too long") }
      k := k + 1
      lbuf%k := ch
    } REPEAT
    selectinput(old)
    lbuf%0 := k
    { LET i = 1
      WHILE i <= k & lbuf%i = ' ' DO i := i + 1
      IF i <= k DO n := progline(i, n + 1)
    }
    tmptop := t0
  } REPEATUNTIL ch = endstreamch
  endstream(loadscb)
  loadscb := 0
}

// *command and OSCLI: *CAT (or *.) [directory], *DELETE file, *RENAME from to, *CDIR directory (07/12/2026);
// the CLI does the rest. A name in double quotes may have spaces
AND star(s) BE
{ LET i, j = 1, 0
  LET w = VEC 3
  LET arg = VEC 64
  AND arg2 = VEC 64
  WHILE i <= s%0 & (s%i = ' ' | s%i = '**') DO i := i + 1
  j := 0
  TEST i <= s%0 & s%i = '.' THEN { j := 1; w%1 := '.'; i := i + 1 }
  ELSE WHILE i <= s%0 & isletter(s%i) DO { IF j < 12 DO { j := j + 1; w%j := capitalch(s%i) }; i := i + 1 }
  w%0 := j
  i := starword(s, i, arg)
  i := starword(s, i, arg2)
  TEST compstring(w, ".") = 0 | compstring(w, "CAT") = 0 THEN
  { IF count DO newl()
    UNLESS plat_cat(arg) DO error(214, "File not found")
    count := 0
  }
  ELSE TEST compstring(w, "DELETE") = 0 THEN
  { UNLESS plat_delete(arg) DO fileerror() }
  ELSE TEST compstring(w, "RENAME") = 0 THEN
  { IF arg%0 = 0 | arg2%0 = 0 DO error(220, "Syntax")
    UNLESS plat_rename(arg, arg2) DO fileerror()
  }
  ELSE TEST compstring(w, "CDIR") = 0 THEN
  { IF arg%0 = 0 DO error(220, "Syntax")
    UNLESS plat_mkdir(arg) DO fileerror()
  }
  ELSE TEST compstring(w, "ESC") = 0 THEN              // *ESC OFF, *ESC ON (as Russell's BASICs, 30/12/2026)
  { FOR k = 1 TO arg%0 DO arg%k := capitalch(arg%k)
    TEST compstring(arg, "OFF") = 0 THEN escoff := TRUE
    ELSE TEST compstring(arg, "ON") = 0 THEN { escoff := FALSE; plat_escape() }
    ELSE error(220, "Syntax")
  }
  ELSE TEST compstring(w, "TIMER") = 0 THEN            // *TIMER ms: ON TIME's period (10 ms on; 250 at first)
  { LET n, k = 0, 1
    WHILE k <= arg%0 & isdigit(arg%k) DO { n := 10 * n + arg%k - '0'; k := k + 1 }
    IF arg%0 = 0 | k <= arg%0 DO error(220, "Syntax")
    ontcs := n < 10 -> 1, n / 10
  }
  ELSE TEST compstring(w, "FX") = 0 THEN               // the BBC Micro's OS settings: *FX 19 waits for
  { LET n, k = 0, 1                                    // the vertical blanking (22/12/2026), the rest
    WHILE k <= arg%0 & isdigit(arg%k) DO { n := 10 * n + arg%k - '0'; k := k + 1 }   // do nothing here
    IF n = 19 DO plat_flyback()
  }
  ELSE TEST compstring(w, "REFRESH") = 0 THEN RETURN   // Russell's screen updates: none here
  ELSE error(254, "Bad command")
}

// star's next word of s from i into a: up to a space, or "in quotes" (with spaces); the place after it
AND starword(s, i, a) = VALOF
{ LET j = 0
  WHILE i <= s%0 & s%i = ' ' DO i := i + 1
  TEST i <= s%0 & s%i = '"'
  THEN { i := i + 1
         WHILE i <= s%0 & s%i ~= '"' DO { IF j < 255 DO { j := j + 1; a%j := s%i }; i := i + 1 }
         i := i + 1
       }
  ELSE WHILE i <= s%0 & s%i ~= ' ' DO { IF j < 255 & s%i ~= '"' DO { j := j + 1; a%j := s%i }; i := i + 1 }
  a%0 := j
  RESULTIS i
}

// a file call failed: BBC BASIC's error for why (plat_why, ADFS's numbers)
AND fileerror() BE SWITCHON plat_why() INTO
{ CASE why_exists: error(196, "File exists")
  CASE why_notempty: error(180, "Dir not empty")
  CASE why_badname: error(204, "Bad name")
  CASE why_denied: error(189, "Access violation")
  CASE why_full: error(198, "Disc full")
  DEFAULT: error(214, "File not found")
}

// a line from the console into lbuf, edited (edit.h: the cursor keys; the history but for INPUT's):
// FALSE at the input's end; Esc is an Escape error (10/12/2026: it was FALSE, which left BASIC at the
// prompt). After EDIT, the line starts as the one listed
AND readline() = rdline(edhist)

AND rdline(hist) = VALOF
{ LET r = 0
  UNLESS edpre DO lbuf%0 := 0
  edpre := FALSE
  r := edline(lbuf, lbuf%0 > 238 -> lbuf%0, 238, hist, edkey)
  newl()
  prow := 0
  IF r = 27 DO { plat_escape(); error(17, "Escape") }    // (the key's Escape flag cleared too)
  RESULTIS r = 0
}

// EDIT n: line n, listed, to be edited at the next prompt (as Brandy's EDIT n; 10/12/2026)
AND doedit() BE
{ LET n = readnum()
  LET l = 0
  IF n < 0 DO error(16, "Syntax error")
  l := findline(n)
  IF atend(l) | lineno(l) ~= n DO error(41, "No such line")
  capbuf := lbuf
  lbuf%0 := 0
  listline(l, FALSE)
  capbuf := 0
  { LET i = 1                                            // a space after the number, to read
    WHILE i <= lbuf%0 & isdigit(lbuf%i) DO i := i + 1
    IF lbuf%0 < 255 DO
    { FOR j = lbuf%0 TO i BY -1 DO lbuf%(j + 1) := lbuf%j
      lbuf%i, lbuf%0 := ' ', lbuf%0 + 1
    }
  }
  edpre := TRUE
}

// lbuf's line from i, a program line: put in the program. Its number, or n if it has none
AND progline(i, n) = VALOF
{ IF isdigit(lbuf%i) DO
  { n := 0
    WHILE i <= lbuf%0 & isdigit(lbuf%i) DO
    { n := n * 10 + lbuf%i - '0'
      IF n > 32767 DO error(0, "Line number too big")
      i := i + 1
    }
    WHILE i <= lbuf%0 & lbuf%i = ' ' DO i := i + 1
  }
  IF n > 32767 DO error(0, "Line number too big")
  insertline(n, ibuf * 4, tokenise(lbuf, i, ibuf * 4))
  RESULTIS n
}
