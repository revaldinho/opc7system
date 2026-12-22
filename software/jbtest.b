// jbtest.b - test of the boot ROM's jump block (28/11/2026: ../doc/jumpblock.md), with or without the
// display (the TXT, GRA and SCR calls only with one). Its output is the same either way: jbtest, ab
// (CON WRCH to the UART, and to the screen too if there is one) and PASS, or a FAIL line for each check
// that fails. KL SET INTERRUPT's handlers, which BCPL can't be, are tested by jbint.s.
GET "libhdr"
GET "opc7sys"
GLOBAL { bad: ug2 }

LET check(name, got, want) BE UNLESS got = want DO
{ writef("FAIL %s: %n (%x8), expected %n*n", name, got, got, want)
  bad := bad + 1
}

AND checkin(name, got, lo, hi) BE UNLESS lo <= got <= hi DO
{ writef("FAIL %s: %n, expected %n to %n*n", name, got, lo, hi)
  bad := bad + 1
}

AND time() = sys(Sys_ext, KL_TIME_PLEASE, 0)

// a line by the BCPL routine devices.b had before GRA LINE: each of its points on the frame must be set;
// the result is the number of them
AND refline(x0, y0, x1, y1) = VALOF
{ LET dx = ABS(x1 - x0)
  LET dy = ABS(y1 - y0)
  LET sx = x0 < x1 -> 1, -1
  LET sy = y0 < y1 -> 1, -1
  LET err = dx - dy
  LET n = 0
  { LET e2 = 2 * err
    IF 0 <= x0 < scr_w & 0 <= y0 < scr_h DO
    { IF point(x0, y0) = 0 DO { writef("FAIL line: %n, %n not set*n", x0, y0); bad := bad + 1 }
      n := n + 1
    }
    IF x0 = x1 & y0 = y1 RESULTIS n
    IF e2 > -dy DO err, x0 := err - dy, x0 + sx
    IF e2 < dx  DO err, y0 := err + dx, y0 + sy
  } REPEAT
}

// the pixels set in the frame (v: 4096 words)
AND pixels(v) = VALOF
{ LET n = 0
  inblk(io_frame, v, 4096)
  FOR i = 0 TO 4095 DO
  { LET w = v!i
    WHILE w DO { n := n + 1; w := w & (w - 1) }
  }
  RESULTIS n
}

AND line(name, x0, y0, x1, y1, v) BE
{ scrclear()
  drawline(x0, y0, x1, y1, TRUE)
  check(name, pixels(v), refline(x0, y0, x1, y1))
}

AND start() = VALOF
{ LET t, a, b, c, scr, ctl = 0, 0, 0, 0, 0, 0
  LET v = getvec(4095)
  bad := 0
  initstreams()
  writes("jbtest*n")

  // KL
  check("version", callrom(KL_VERSION), #x100)
  check("platform", callr2(), plat_opc7sys)
  t := time()
  checkin("time", !sys_ticks - t, 0, 1)
  sys(Sys_ext, KL_TIME_SET, 100000)
  checkin("time set", time(), 100000, 100001)
  t := time()
  sys(Sys_ext, KL_DELAY, 3)
  checkin("delay", time() - t, 3, 4)
  a := sys(Sys_ext, KL_CYCLES, 0)
  checkin("cycles", inw(io_cycles) - a, 1, 2000)
  check("clock", sys(Sys_ext, KL_CLOCK, 0), inw(io_clock))
  sys(Sys_ext, KL_FLUSH_CACHES, 2)
  a := callrom(KL_SET_VECTOR, KL_CLOCK, 0)          // KL CLOCK's routine...
  check("set vector", callrom(KL_SET_VECTOR, KL_CLOCK, a), 0)
  checkin("routine", a, #xA00, #xFFF)
  check("set vector C", sys(Sys_ext, KL_CLOCK, 0), inw(io_clock))
  c := callrom(KL_SET_VECTOR, KL_CYCLES, a)         // ...as KL CYCLES
  check("redirected", sys(Sys_ext, KL_CYCLES, 0), inw(io_clock))
  check("restored", callrom(KL_SET_VECTOR, KL_CYCLES, c), a)
  a := sys(Sys_ext, KL_CYCLES, 0)                   // (one at a time: BCPL may evaluate either side first)
  checkin("cycles again", inw(io_cycles) - a, 1, 2000)
  check("not a slot", callrom(KL_SET_VECTOR, KL_VERSION + 9, a), 0)
  check("not a slot 2", callrom(KL_SET_VECTOR, JB_BCPL, a), 0)
  check("not a slot 3", callrom(KL_SET_VECTOR, #x1000, a), 0)
  check("the tick's source", callrom(KL_SET_INTERRUPT, int_timer1, a), 0)
  check("the keyboard's source", callrom(KL_SET_INTERRUPT, int_ps2, a), 0)
  check("no source 9", callrom(KL_SET_INTERRUPT, 9, a), 0)   // (8: the CPU's int_b[1], 14/12/2026)
  check("mask", inw(io_intmask), (1 << int_timer1) | (1 << int_ps2))

  // SIO and CON (no input: the UART has nothing)
  check("sio test", sys(Sys_ext, SIO_TEST, 0) & 3, 1)
  check("sio read", sys(Sys_ext, SIO_READ_CHAR, 0), -1)
  check("con read", sys(Sys_ext, CON_READ_CHAR, 0), -1)
  check("con escape", sys(Sys_ext, CON_TEST_ESCAPE, 0), 0)   // (22/12/2026)

  // TXT SET MATRIX and TXT GET MATRIX (14/12/2026): the font in the tables' RAM, write protected
  { LET w0, w1 = callrom(TXT_GET_MATRIX, 224), callr2()   // (224's own, to put back)
    check("wp on", inw(io_memprot), 1)
    callrom(TXT_SET_MATRIX, 224, #x183C7EFF, #x81422418)
    check("get matrix", callrom(TXT_GET_MATRIX, 224), #x183C7EFF)
    check("get matrix 2", callr2(), #x81422418)
    check("matrix in RAM", !448, #x183C7EFF)
    check("wp kept, nothing dropped", inw(io_memprot), 1)
    !448 := 0                                        // a store of the program's own: ignored
    check("store ignored", !448, #x183C7EFF)
    checkin("dropped", inw(io_memprot), 1, 3)          // (3 once the store reaches the memory)
    outw(io_memprot, 3)                              // the flag cleared, WP on
    check("not a character", callrom(TXT_SET_MATRIX, 256, 0, 0), 0)
    check("not a character 2", callrom(TXT_GET_MATRIX, 256), 0)
    outw(io_memprot, 0)                              // WP off: TXT SET MATRIX leaves it so
    callrom(TXT_SET_MATRIX, 224, #x0F0F0F0F, 0)
    check("wp left off", inw(io_memprot), 0)
    outw(io_memprot, 1)
    callrom(TXT_SET_MATRIX, 224, w0, w1)
    check("put back", callrom(TXT_GET_MATRIX, 224), w0)
  }

  // SCR and the screen
  scr := sys(Sys_ext, SCR_PRESENT, 0)
  check("present", scr, inw(io_vidctl) = 0 -> 0, 1)
  TEST scr THEN
  { scrclear()
    check("con output", callrom(CON_SET_OUTPUT, 3), 3)        // (the UART and the screen at g, 22/12/2026)
    writes("ab")                                    // to both
    check("con screen", inw(io_cursor), 2)
    newline()
    callrom(CON_SET_OUTPUT, 2)
    writes("cd")                                    // the screen alone
    check("con screen only", inw(io_cursor), #x102)
    check("con back", callrom(CON_SET_OUTPUT, 1), 2)

    callrom(TXT_SET_CURSOR, 5, 7)
    check("cursor", inw(io_cursor), #x705)
    check("get cursor col", callrom(TXT_GET_CURSOR), 5)
    check("get cursor row", callr2(), 7)
    callrom(TXT_DRAW_CHAR, 'A', 63, 31)
    check("draw char", inw(io_cursor), #x705)
    { LET w0, w1 = callrom(TXT_GET_MATRIX, 224), callr2()
      callrom(TXT_SET_MATRIX, 224, #x183C7EFF, #x81422418)
      callrom(TXT_DRAW_CHAR, 224, 0, 0)               // its new shape drawn: the frame's bytes
      check("matrix drawn", inw(io_frameb), #x18)
      check("matrix drawn 2", inw(io_frameb + 64 * 3), #xFF)
      check("matrix drawn 3", inw(io_frameb + 64 * 7), #x18)
      callrom(TXT_SET_INVERSE, 1)                      // inverse: the glyph, scrolling, clearing
      callrom(TXT_DRAW_CHAR, 224, 0, 0)
      check("inverse drawn", inw(io_frameb), #xE7)
      check("inverse drawn 2", inw(io_frameb + 64 * 3), 0)
      scrscroll()
      check("inverse scroll", inw(io_frameb + 64 * 255), #xFF)
      check("inverse scroll 2", inw(io_frameb + 64 * 247), 0)
      scrclear()
      check("inverse clear", inw(io_frameb), #xFF)
      callrom(TXT_SET_INVERSE, 0)
      scrclear()
      check("not inverse", inw(io_frameb), 0)
      callrom(TXT_SET_CURSOR, 5, 7)
      callrom(TXT_SET_MATRIX, 224, w0, w1)
    }
    ctl := inw(io_vidctl) & 3
    callrom(TXT_SET_COLOURS, 3, 5, 6)
    check("colours", inw(io_vidctl) & #x7FFF, (6 << 12) + (5 << 8) + (3 << 4) + ctl)
    check("get fg", callrom(TXT_GET_COLOURS), 3)
    check("get bg", callr2(), 5)
    check("get border", callr3(), 6)
    callrom(TXT_SET_COLOURS, 7, 0, 0)
    sys(Sys_ext, TXT_CUR_ON, 0)
    check("cursor on", inw(io_vidctl) & 2, 2)
    sys(Sys_ext, TXT_CUR_OFF, 0)
    check("cursor off", inw(io_vidctl) & 2, 0)
    sys(Sys_ext, SCR_OFF, 0)
    check("off", inw(io_vidctl) & 1, 0)
    check("still present", sys(Sys_ext, SCR_PRESENT, 0), 1)
    sys(Sys_ext, SCR_ON, 0)
    check("on", inw(io_vidctl) & 1, 1)

    scrclear()
    plot(10, 10, TRUE)
    check("plot", point(10, 10), 1)
    check("plot word", inw(io_frame + 160), #x00200000)
    plot(10, 10, 2)
    check("invert", point(10, 10), 0)
    plot(10, 10, 2)
    check("invert 2", point(10, 10), 1)
    plot(10, 10, FALSE)
    check("clear", point(10, 10), 0)
    check("off frame", point(-1, 0) + point(512, 0) + point(0, 256), 0)
    plot(511, 255, 1)
    check("corner", inw(io_frame + 4095), 1)
    line("line 1", 0, 0, 511, 255, v)
    line("line 2", 511, 0, 0, 255, v)
    line("vertical", 100, 200, 100, 50, v)
    line("horizontal", 20, 30, 300, 30, v)
    line("point", 5, 5, 5, 5, v)
    line("steep", 300, 10, 310, 250, v)
    line("partly off", -10, -20, 40, 30, v)
    line("off", 600, 0, 700, 100, v)
    scrclear()

    sys(Sys_ext, SCR_WAIT_FLYBACK, 0)
    check("flyback", inw(io_vidctl) < 0, TRUE)
  }
  ELSE writes("ab*n")                               // as the screen's part would to the UART

  IF bad = 0 DO writes("PASS*n")
  RESULTIS 0
}
