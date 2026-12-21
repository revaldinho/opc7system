// colrom.b - the ROM's calls on the ULX3S's colour display (21/12/2026; ../doc/colour.md, ../doc/jumpblock.md): in each
// of its eight modes the shape and screens (SCR MODE INFO, GET SCREENS), text (the pen and paper, wrapping, tab,
// backspace, scrolling; each cell compared with the font), the graphics pen's actions, fills, lines and triangles,
// double buffering (SCR SET SCREENS) and the inks, each checked by reading pixels back (GRA TEST). Needs VIDEO=2
// (sysrun.sh). Prints what fails, then the count.
GET "libhdr"
GET "opc7sys"

STATIC { fails = 0; mode = 0; w = 0; h = 0; bpp = 0; cols = 0; rows = 0; top = 0 }

LET check(name, got, want) BE UNLESS got = want DO
{ writef("mode %n %s: %n, not %n*n", mode, name, got, want); fails := fails + 1 }

// the cell at col, row: character ch in ink fg on ink bg?
AND cellis(col, row, ch, fg, bg) = VALOF
{ LET a = callrom(TXT_GET_MATRIX, ch)
  LET b = callr2()
  FOR k = 0 TO 7 DO
  { LET bits = (k < 4 -> a >> (24 - 8 * k), b >> (24 - 8 * (k - 4))) & 255
    FOR i = 0 TO 7 DO
      UNLESS point(8 * col + i, 8 * row + k) = ((bits >> (7 - i) & 1) = 1 -> fg, bg) RESULTIS FALSE
  }
  RESULTIS TRUE
}

AND out(ch) BE callrom(TXT_OUTPUT_RAW, ch)

AND cursor() = VALOF { LET c = callrom(TXT_GET_CURSOR); RESULTIS c + 256 * callr2() }

// the pixels from x0, y0 to x1, y1 (inclusive) in ink c
AND count(x0, y0, x1, y1, c) = VALOF
{ LET n = 0
  FOR y = y0 TO y1 FOR x = x0 TO x1 IF point(x, y) = c DO n := n + 1
  RESULTIS n
}

// every 7th pixel across and 5th down in ink c? (a whole screen, sampled)
AND all(c) = VALOF
{ FOR y = 0 TO h - 1 BY 5 FOR x = 0 TO w - 1 BY 7 UNLESS point(x, y) = c RESULTIS FALSE
  RESULTIS point(w - 1, h - 1) = c
}

// what action a of colour c does to ink o
AND act(a, c, o) = VALOF SWITCHON a INTO
{ CASE 0: RESULTIS c & top
  CASE 1: RESULTIS (o | c) & top
  CASE 2: RESULTIS o & c & top
  CASE 3: RESULTIS (o NEQV c) & top
  CASE 4: RESULTIS (NOT o) & top
  DEFAULT: RESULTIS o
}

AND testmode(m) BE
{ LET v = VEC 5
  LET dims = TABLE 512, 256, 1, 4,  512, 256, 4, 1,  320, 256, 2, 3,  320, 256, 4, 1,
                   160, 256, 4, 3,  640, 400, 1, 2,  640, 400, 2, 1,  640, 200, 4, 1
  LET paper, n, x, y = 0, 0, 0, 0
  mode := m
  check("set", scrsetmode(m), TRUE)
  check("get", scrgetmode(), m)
  check("info", scrmodeinfo(m, v), TRUE)
  w, h, bpp := v!0, v!1, v!2
  check("width", w, dims!(4 * m)); check("height", h, dims!(4 * m + 1)); check("bits", bpp, dims!(4 * m + 2))
  callrom(SCR_GET_SCREENS)
  check("screens", callr3(), dims!(4 * m + 3))
  check("shown", callrom(SCR_GET_SCREENS), 0); check("drawn", callr2(), 0)
  cols, rows, top := w / 8, h / 8, (1 << bpp) - 1
  check("pen at first", callrom(TXT_GET_PEN), bpp = 1 -> 1, bpp = 2 -> 3, 7)
  check("cleared", all(0), TRUE)

  // text
  paper := bpp = 1 -> 0, 1
  callrom(TXT_SET_PEN, top); callrom(TXT_SET_PAPER, paper)
  check("pen", callrom(TXT_GET_PEN), top); check("paper", callr2(), paper)
  scrgoto(3, 2); out('A')
  check("A", cellis(3, 2, 'A', top, paper), TRUE)
  check("after A", cursor(), 4 + 2 * 256)
  scrgoto(cols - 1, 5); out('B')
  check("full line", cursor(), cols + 5 * 256)
  out('C')
  check("B", cellis(cols - 1, 5, 'B', top, paper), TRUE)
  check("C wrapped", cellis(0, 6, 'C', top, paper), TRUE)
  out(8); out(8)
  check("backspace up", cursor(), cols - 1 + 5 * 256)
  scrgoto(cols - 3, 7); out(9)
  check("tab", cursor(), cols + 7 * 256)
  scrgoto(0, rows - 1); out('D'); out(10)
  check("scrolled", cursor(), (rows - 1) * 256)
  check("D up", cellis(0, rows - 2, 'D', top, paper), TRUE)
  check("A up", cellis(3, 1, 'A', top, paper), TRUE)
  check("new line", count(0, h - 8, w - 1, h - 1, paper), 8 * w)
  callrom(TXT_SET_INVERSE, 1); scrgoto(5, 9); out('E'); callrom(TXT_SET_INVERSE, 0)
  check("inverse", cellis(5, 9, 'E', paper, top), TRUE)
  callrom(TXT_DRAW_CHAR, 'F', 6, 9)
  check("draw char", cellis(6, 9, 'F', top, paper), TRUE)
  out(12)
  check("clear", all(paper), TRUE)
  check("clear's cursor", cursor(), 0)

  // the pen's actions, on a pixel at each of its eight places in a port, from each ink
  x, y := w - 9, h - 3
  FOR a = 0 TO 5 FOR c = 0 TO top FOR o = 0 TO top DO
  { LET px = x + (a + c + o) REM 8
    setpen(o, 0); plot(px, y, 4)
    setpen(c, a); plot(px, y, 4)
    check("action", point(px, y), act(a, c, o))
  }
  plot(x, y, 0); check("clear a point", point(x, y), 0)
  plot(x, y, TRUE); check("set a point", point(x, y), 1)
  plot(x, y, 2); check("invert a point", point(x, y), top - 1)
  plot(x, y, 5); check("leave a point", point(x, y), top - 1)
  plot(-1, 0, TRUE); plot(w, 0, TRUE); plot(0, h, TRUE)
  check("off the screen", point(-1, 0) + point(w, 0) + point(0, h), 0)

  // fills, from and to each place in a port
  setpen(top, 0)
  FOR i = 0 TO 7 DO fillrect(10 + i, 20 + 2 * i, 3 + 2 * i, 2, 4)
  n := 0
  FOR i = 0 TO 7 DO n := n + count(0, 20 + 2 * i, 60, 21 + 2 * i, top) - 2 * (3 + 2 * i)
  check("rectangles", n, 0)
  check("not past them", count(0, 18, 60, 19, top) + count(0, 36, 60, 37, top), 0)
  fillrect(-5, 50, w + 10, 1, TRUE)
  check("a row, clipped", count(0, 50, w - 1, 50, 1), w)
  drawline(0, h - 1, w - 1, 0, TRUE)
  check("line ends", point(0, h - 1) + point(w - 1, 0), 2)
  setpen(top, 0)
  { LET t = VEC 5
    t!0, t!1, t!2, t!3, t!4, t!5 := 0, h - 1, w - 1, h - 1, w / 2, h / 2
    filltri(t, 4)
    check("triangle in", count(w / 2, h - 2, w / 2 + 1, h - 2, top) + count(w / 2, h / 2 + 1, w / 2, h / 2 + 1, top), 3)
    check("triangle out", point(5, h / 2 + 2) = top, FALSE)
  }

  // the screens
  n := callrom(SCR_GET_SCREENS); n := callr3()
  check("no such screen", callrom(SCR_SET_SCREENS, n, 0), 0)
  IF n > 1 DO
  { plot(3, 3, 0)
    check("screen 1", callrom(SCR_SET_SCREENS, 0, 1), 1)
    callrom(SCR_GET_SCREENS); check("drawn", callr2(), 1)
    out(12); plot(3, 3, TRUE)
    check("drawn on 1", point(3, 3), 1)
    callrom(SCR_SET_SCREENS, 0, 0)
    check("not on 0", point(3, 3), 0)
    callrom(SCR_SET_SCREENS, 1, 1)
    check("still on 1", point(3, 3), 1)
    scrgoto(0, rows - 1); out('G'); out(10)
    check("scrolled on 1", cellis(0, rows - 2, 'G', top, paper), TRUE)
    callrom(SCR_SET_SCREENS, 0, 0)                   // (every screen moved up a line: 0's point at 3, 3 now at 3, -5)
    check("0 moved up too", point(3, 3), paper)
  }

  // the inks
  check("set ink", callrom(SCR_SET_INK, 2, #x123, #x456), 1)
  check("get ink", callrom(SCR_GET_INK, 2), #x123); check("its second", callr2(), #x456)
  check("ink 16", callrom(SCR_SET_INK, 16, 0, 0), 0)
}

LET start() = VALOF
{ LET v = VEC 5
  initstreams()
  check("modes", inw(#x46) & 255, 8)
  check("no mode 8", scrsetmode(8), FALSE)
  FOR m = 0 TO 7 DO testmode(m)
  scrsetmode(0)
  writef("colrom: %n failed*n", fails)
  RESULTIS 0
}
