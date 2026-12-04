// streamtest.b - test of streams.b, devices.b and the ROM's text routines (24/11/2026; needs VIDEO 1). What can
// be read back is checked here: the frame against draws of the same characters, the cursor, I/O block copies.
// Prints to the UART; the screen is left with text on it.
GET "libhdr"
GET "opc7sys"
GLOBAL { bad: ug2 }

LET check(name, got, want) BE UNLESS got = want DO
{ writef("FAIL %s: %x8, expected %x8*n", name, got, want)
  bad := bad + 1
}

// the 8 bytes of the character at col, row, as two words
AND cell(col, row, v) BE
{ LET p = io_frameb + (row << 9) + col
  v!0, v!1 := 0, 0
  FOR k = 0 TO 7 DO v!(k >> 2) := (v!(k >> 2) << 8) | inw(p + (k << 6))
}

// the character at col, row must be ch, by drawing ch at a spare place (63, 31) and comparing
AND checkch(name, col, row, ch) BE
{ LET a = VEC 1
  AND b = VEC 1
  cell(col, row, a)
  scrdraw(ch, 63, 31)
  cell(63, 31, b)
  scrdraw(' ', 63, 31)
  check(name, a!0, b!0)
  check(name, a!1, b!1)
}

AND start() = VALOF
{ LET uart, screen, both, nil = 0, 0, 0, 0
  LET v = VEC 99
  AND w = VEC 99
  bad := 0
  writef("before the streams*n")
  initstreams()
  uart, screen := findoutput("UART:"), findoutput("screen:")
  both, nil := findoutput("BOTH:"), findoutput("NIL:")
  check("output()", output(), findoutput("CON:"))      // the console at first (04/12/2026)
  check("input()", input(), findinput("CON:"))
  check("unknown", findoutput("XYZ:"), 0)
  check("no input", findinput("SCREEN:"), 0)
  writef("to the UART %n*n", 1)

  // block I/O
  FOR i = 0 TO 99 DO v!i := i * #x01010107 + 3
  outblk(io_frame + 1000, v, 100)
  inblk(io_frame + 1000, w, 100)
  FOR i = 0 TO 99 DO check("blk", w!i, v!i)
  FOR i = 0 TO 9 DO check("inw", inw(io_frame + 1000 + i), v!i)
  outblk(io_frame + 1000, v, 0)
  fillports(io_frame + 1000, #x5A5A5A5A, 50)
  check("fill", inw(io_frame + 1049), #x5A5A5A5A)
  check("fill end", inw(io_frame + 1050), v!50)

  // the screen (every word set, so that a clear that stops early shows)
  fillports(io_frame, -1, 4096)
  scrclear()
  check("clear", inw(io_frame + 1000), 0)
  check("clear first", inw(io_frame), 0)
  check("clear last", inw(io_frame + 4095), 0)
  check("cursor", inw(io_cursor), 0)
  selectoutput(screen)
  writes("Hello, screen")
  selectoutput(uart)
  check("cursor 1", inw(io_cursor), 13)
  checkch("H", 0, 0, 'H')
  checkch("e", 1, 0, 'e')
  checkch("n", 12, 0, 'n')
  checkch("space", 6, 0, ' ')
  // known glyphs, as bytes: A and F of unscii-8
  scrdraw('A', 5, 3)
  cell(5, 3, v)
  check("A", v!0, #x183C6666)
  check("A", v!1, #x7E666600)
  scrdraw('F', 63, 30)
  cell(63, 30, v)
  check("F", v!0, #x7E60607C)
  check("F", v!1, #x60606000)
  scrdraw(#x86, 0, 5)                         // quadrants: upper right and lower left
  cell(0, 5, v)
  check("quad", v!0, #x0F0F0F0F)
  check("quad", v!1, #xF0F0F0F0)
  check("cursor kept", inw(io_cursor), 13)

  // control characters
  selectoutput(screen)
  writes("*n  x*cy*bz*tT")
  selectoutput(uart)
  checkch("ret y z", 0, 1, 'z')
  checkch("after bs", 2, 1, 'x')
  checkch("tab", 8, 1, 'T')
  check("cursor 2", inw(io_cursor), #x109)

  // a full line, then a new line: one new line; a full line and a character wraps
  scrgoto(0, 10)
  selectoutput(screen)
  FOR i = 1 TO 64 DO wrch('0' + i MOD 10)
  selectoutput(uart)
  check("full", inw(io_cursor), #xA40)
  selectoutput(screen)
  wrch('*n')
  selectoutput(uart)
  check("full nl", inw(io_cursor), #xB00)
  selectoutput(screen)
  FOR i = 1 TO 65 DO wrch('a' + i MOD 26)
  selectoutput(uart)
  check("wrap", inw(io_cursor), #xC01)
  checkch("wrapped", 0, 12, 'a' + 65 MOD 26)
  checkch("line 10", 63, 10, '4')

  // scrolling: from the last line
  scrclear()
  scrgoto(0, 1)
  selectoutput(screen)
  writes("second line")
  selectoutput(uart)
  scrgoto(5, 31)
  selectoutput(screen)
  writes("bottom*nnew")
  selectoutput(uart)
  check("scrolled", inw(io_cursor), #x1F03)
  checkch("up 1", 0, 0, 's')
  checkch("up 30", 5, 30, 'b')
  checkch("new", 0, 31, 'n')
  checkch("cleared", 3, 31, ' ')
  FOR c = 5 TO 10 DO checkch("cleared", c, 31, ' ')   // where "bottom" was

  // both, nothing, and back; pixels
  selectoutput(both)
  writes("on both*n")
  selectoutput(nil)
  writes("on neither*n")
  selectoutput(uart)
  checkch("both", 0, 30, 'n')
  fillports(io_frame, 0, 4096)
  plot(0, 0, TRUE)
  plot(511, 255, TRUE)
  plot(33, 2, TRUE)
  plot(34, 2, TRUE)
  plot(33, 2, FALSE)
  plot(512, 0, TRUE)
  plot(0, -1, TRUE)
  check("plot 0", inw(io_frame), #x80000000)
  check("plot end", inw(io_frame + 4095), 1)
  check("plot off", inw(io_frame + 33), #x20000000)
  check("plot out", inw(io_frame + 16), 0)
  drawline(0, 100, 511, 100, TRUE)
  check("line", inw(io_frame + 1600), -1)
  check("line", inw(io_frame + 1615), -1)
  check("line", inw(io_frame + 1616), 0)
  drawline(100, 255, 100, 200, TRUE)
  check("vertical", inw(io_frame + 200 * 16 + 3), #x80000000 >> 4)
  drawline(0, 0, 31, 31, TRUE)
  check("diagonal", inw(io_frame + 16 * 17), #x80000000 >> 17)

  scrcursor(FALSE)
  scrcolours(3, 1, 4)
  check("colours", inw(io_vidctl) & #x7FFFFFFF, #x4131)
  scrcursor(TRUE)
  check("cursor on", inw(io_vidctl) & #x7FFFFFFF, #x4133)
  scrcolours(7, 0, 0)
  check("cursor kept on", inw(io_vidctl) & #x7FFFFFFF, #x0073)
  scrcursor(FALSE)
  check("cursor off", inw(io_vidctl) & #x7FFFFFFF, #x0071)
  scrclear()
  selectoutput(both)
  FOR ch = 32 TO 126 DO wrch(ch)
  newline()
  selectoutput(screen)
  FOR r = 0 TO 7 DO
  { FOR c = 0 TO 31 DO scrdraw(r * 32 + c, c, 10 + r) }
  selectoutput(uart)
  TEST bad THEN writef("%n FAILED*n", bad) ELSE writes("PASS*n")
  RESULTIS 0
}
