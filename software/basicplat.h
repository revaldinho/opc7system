// basicplat.h - OPC7 BASIC's platform part on the OPC7 system (basic.b GETs it after opc7sys.h). A
// cintsys version of it lets the interpreter be built and tested natively.
MANIFEST { plat_reserve = 8192 }              // words of heap left free beside BASIC's memory
STATIC { plat_tramp = 0 }                     // plat_call's trampoline: r6 and r7, then the code
STATIC { plat_bbckeys = 0 }                   // BBC key numbers to PS/2 ones (plat_keydown)

LET plat_init() BE
{ initstreams(); setpen(1, 0)
  plat_bbckeys := TABLE
      #x5912, #x9414, #x0, #x0, #x0, #x0, #x0, #x0, #x0, #x0, #x0, #x0, #x0, #x0, #x0, #x0,
      #x15, #x26, #x25, #x2E, #xC, #x3E, #x83, #x4E, #x55, #xEB, #x0, #x0, #x0, #x0, #x0, #x0,
      #x9, #x1D, #x24, #x2C, #x3D, #x43, #x46, #x45, #xE, #xF2, #x0, #x0, #x0, #x0, #x0, #x0,
      #x16, #x1E, #x23, #x2D, #x36, #x3C, #x44, #x4D, #x54, #xF5, #x0, #x0, #x0, #x0, #x0, #x0,
      #x58, #x1C, #x22, #x2B, #x35, #x3B, #x42, #x5D, #x52, #x5A, #x0, #x0, #x0, #x0, #x0, #x0,
      #x0, #x1B, #x21, #x34, #x33, #x31, #x4B, #x4C, #x5B, #x66, #x0, #x0, #x0, #x0, #x0, #x0,
      #xD, #x1A, #x29, #x2A, #x32, #x3A, #x41, #x49, #x4A, #xE9, #x0, #x0, #x0, #x0, #x0, #x0,
      #x76, #x5, #x6, #x4, #x3, #xB, #xA, #x1, #x61, #xF4, #x0, #x0, #x0, #x0, #x0, #x0
  plat_tramp := getvec(5)
  plat_tramp!0 := #x1B6F0002                  // ld r6, pc, 2     (pc: the next instruction's address)
  plat_tramp!1 := #x1B7F0002                  // ld r7, pc, 2
  plat_tramp!2 := #x1BFF0002                  // ld pc, pc, 2     (the code returns through r13 to JB_BCPL)
}
AND plat_memsize() = maxvec() - plat_reserve  // the words BASIC can have, after its other vectors
AND plat_align(a, b) = (b - a) & 8191         // the words from a to the next place that shares b's cache line
                                               // (8192: the ULX3S's data cache; a multiple of the Tang Nano's 4096)
AND plat_time() = sys(Sys_cputime) / 10       // centiseconds
AND plat_rtcget(v) = rtcget(v)                  // the calendar clock (devices.b: the ULX3S's): FALSE if none, or not set
AND plat_rtcset(v) = rtcset(v)
AND plat_hwreals() = (inw(io_mdcst) >> 16) = #x4D44   // the multiply/divide unit there (for opc7sys.h's realadd...)?
AND plat_escape() = sys(Sys_ext, CON_TEST_ESCAPE, 0) = 1   // the keyboard's Esc or the UART's (22/12/2026)
AND plat_readkey() = sys(Sys_ext, CON_READ_CHAR, 0)  // a key, or -1 if none is waiting
AND plat_flushkeys() BE sys(Sys_ext, KM_FLUSH, 0)    // the keys waiting dropped (an Escape's 27 among them)
AND plat_cls() BE scrclear()
AND plat_tab(x, y) BE scrgoto(x, y)
AND plat_cursor(on) BE scrcursor(on)         // the text cursor shown or not (VDU 23,1,n)
// text's colours (22/12/2026): the colour display's pen and paper; the Tang Nano's display (one mode, so
// 2 or more modes means colour) keeps the pen but doesn't use it, and has inverse text for a paper not 0
AND plat_textpen(c) BE callrom(TXT_SET_PEN, c)
AND plat_textpaper(c) BE TEST (inw(#x46) & 255) > 1 THEN callrom(TXT_SET_PAPER, c)
                         ELSE callrom(TXT_SET_INVERSE, c ~= 0 -> 1, 0)
AND plat_charset(c, w0, w1) BE callrom(TXT_SET_MATRIX, c, w0, w1)   // a character's shape (VDU 23,c,...)
AND plat_getchar(c, v) BE { v!0 := callrom(TXT_GET_MATRIX, c); v!1 := callr2() }   // and back (VDU 5, 30/12/2026)
// INKEY with a negative number (14/12/2026): whether BBC key k (INKEY(-(k+1)), its internal key number,
// 0-127) is held, from the ROM's KM TEST KEY (PS/2 key numbers: the set 2 code, 0x80 + it for an extended
// key). plat_bbckeys maps each BBC key to its PS/2 key at the same place on a UK keyboard (f0 is F10, COPY
// End; 0: none), or two (Shift, Ctrl: either side), the second << 8.
AND plat_keydown(k) = VALOF
{ LET p = k >= 0 & k <= 127 -> plat_bbckeys!k, 0
  IF p = 0 RESULTIS FALSE
  IF callrom(KM_TEST_KEY, p & #xFF) = 1 RESULTIS TRUE
  RESULTIS p >> 8 ~= 0 & callrom(KM_TEST_KEY, p >> 8) = 1
}
// graphics (05/12/2026): pixels, the ROM's calls (devices.b; ../doc/jumpblock.md)
AND plat_getmode() = scrgetmode()
AND plat_modeinfo(n, v) = scrmodeinfo(n, v)    // v!0, v!1, v!2: width, height, bits a pixel
AND plat_setmode(n) BE scrsetmode(n)
AND plat_pen(c, a) BE setpen(c, a)
AND plat_plot(x, y, m) BE plot(x, y, m)
AND plat_line(x0, y0, x1, y1, m) BE drawline(x0, y0, x1, y1, m)
AND plat_rect(x, y, w, h, m) BE fillrect(x, y, w, h, m)
AND plat_tri(v, m) BE filltri(v, m)
AND plat_point(x, y) = point(x, y)
// CALL and USR: machine code at word address a, called as a jump block call (../doc/jumpblock.md): r1-r7
// v!0 to v!6 (A% to G%), the result r1, return by mov pc, r13, r8-r12 and r14 kept. callrom (JB_BCPL) gives
// r1-r5; the trampoline loads r6 and r7 from its words 3 and 4 and jumps to word 5's address. The
// instruction cache is flushed first, as the code may just have been stored (the data cache writes through)
AND plat_call(a, v) = VALOF
{ plat_tramp!3, plat_tramp!4, plat_tramp!5 := v!5, v!6, a
  sys(Sys_ext, KL_FLUSH_CACHES, 1)
  RESULTIS callrom(plat_tramp, v!0, v!1, v!2, v!3, v!4)
}
AND plat_setink(i, c1, c2) BE callrom(SCR_SET_INK, i, c1, c2)   // ink i's colours, 0xRGB (22/12/2026)
AND plat_border(c) BE callrom(SCR_SET_BORDER, c)
// the display's start (22/12/2026): e eights of pixels and f pixels into the frame, the colour display's port &44
// (the Tang Nano's display hasn't one); and the wait for the vertical blanking
AND plat_dstart(e, f) BE IF (inw(#x46) & 255) > 1 DO outw(#x44, e | f << 20)
AND plat_flyback() BE sys(Sys_ext, SCR_WAIT_FLYBACK, 0)

// files (05/12/2026): a name with a : is a stream's as it is (UART:, SD:path...); any other is a file on the
// card, from the CLI's current directory (the root if BASIC wasn't run by the CLI), or from the root if it
// starts with / (. and .. as in the CLI)
AND plat_path(name, r) BE                     // the card's path for name, into r
{ LET n, i = 0, 1
  TEST name%0 > 0 & (name%1 = '/' | name%1 = '\') THEN i := 2
  ELSE IF !cli_run DO { LET cwd = !cli_cwd; FOR k = 1 TO cwd%0 DO { n := n + 1; r%n := cwd%k } }
  WHILE i <= name%0 DO
  { LET s = i
    WHILE i <= name%0 & name%i ~= '/' & name%i ~= '\' DO i := i + 1
    TEST i - s = 1 & name%s = '.' THEN {}
    ELSE TEST i - s = 2 & name%s = '.' & name%(s + 1) = '.'
    THEN { WHILE n > 0 & r%n ~= '/' DO n := n - 1
           IF n > 0 DO n := n - 1
         }
    ELSE IF i > s & n < 248 DO
    { IF n > 0 DO { n := n + 1; r%n := '/' }
      FOR k = s TO i - 1 IF n < 251 DO { n := n + 1; r%n := name%k }
    }
    i := i + 1
  }
  r%0 := n
}
AND plat_rdbyte() = rdch()                    // a file's next byte as it is (a tokenised program)
AND plat_find(name, write) = write = 2 -> findupdate(name), write -> findoutput(name), findinput(name)
AND plat_open(name, write) = VALOF            // a stream for the file (write: FALSE, TRUE, or 2 to update), or 0
{ LET p = VEC 64
  AND q = VEC 64
  FOR i = 1 TO name%0 IF name%i = ':' RESULTIS plat_find(name, write)
  plat_path(name, p)
  q%1, q%2, q%3 := 'S', 'D', ':'
  FOR i = 1 TO p%0 DO q%(i + 3) := p%i
  q%0 := p%0 + 3
  RESULTIS plat_find(q, write)
}
AND plat_seek(scb, n) = scb!scb_endfn -> fatseek(scb!(scb_endfn + 1), n), FALSE   // an update stream to byte n
AND plat_ext(scb) = scb!scb_endfn -> fatsize(scb!(scb_endfn + 1)), -1   // a file's length (devices.b's sd_h), or -1
AND plat_delete(name) = VALOF { LET p = VEC 64; plat_path(name, p); RESULTIS fatdelete(p) }
AND plat_rename(a, b) = VALOF { LET p = VEC 64 AND q = VEC 64; plat_path(a, p); plat_path(b, q); RESULTIS fatrename(p, q) }
AND plat_mkdir(name) = VALOF { LET p = VEC 64; plat_path(name, p); RESULTIS fatmkdir(p) }
AND plat_why() = VALOF SWITCHON fatresult2 INTO   // why the last of these failed (basic.b's why_)
{ CASE fe_exists: RESULTIS why_exists
  CASE fe_notempty: RESULTIS why_notempty
  CASE fe_badname: RESULTIS why_badname
  CASE fe_denied: RESULTIS why_denied
  CASE fe_full: RESULTIS why_full
  DEFAULT: RESULTIS why_notfound
}
AND plat_cat(name) = VALOF                    // *CAT: the directory's entries, as the CLI's dir; FALSE if none
{ LET p = VEC 64
  LET n = 0
  plat_path(name, p)
  n := fatdir(p, plat_catent)
  IF n < 0 RESULTIS FALSE
  writef("%n %s*n", n, (n = 1 -> "entry", "entries"))
  RESULTIS TRUE
}
AND plat_catent(name, attr, size, dt) BE      // (dt: written, the FAT date << 16 | time, 31/12/2026)
{ LET d, t = dt >> 16 & #xFFFF, dt & #xFFFF
  writes(name)
  TEST (attr & #x10) ~= 0
  THEN { writes("/"); FOR i = name%0 + 1 TO 22 DO wrch(' '); writes("         ") }
  ELSE { FOR i = name%0 TO 22 DO wrch(' '); writef(" %i8", size) }
  IF d DO writef("  %n-%z2-%z2 %z2:%z2", 1980 + (d >> 9), d >> 5 & 15, d & 31, t >> 11, t >> 5 & 63)
  newline()
}
AND plat_arg() = VALOF                        // the CLI command's second word (BASIC name: CHAIN it), or 0;
{ LET l, i, s, q = 0, 1, 0, FALSE             // "in quotes" for a name with spaces (08/12/2026)
  UNLESS !cli_run RESULTIS 0
  l := !cli_line
  WHILE i <= l%0 & l%i = ' ' DO i := i + 1
  WHILE i <= l%0 & l%i ~= ' ' DO i := i + 1
  WHILE i <= l%0 & l%i = ' ' DO i := i + 1
  IF i > l%0 RESULTIS 0
  s := getvec(64)
  s%0 := 0
  IF l%i = '"' DO { q := TRUE; i := i + 1 }
  WHILE i <= l%0 & (q -> l%i ~= '"', l%i ~= ' ') DO { s%0 := s%0 + 1; s%(s%0) := l%i; i := i + 1 }
  RESULTIS s
}
