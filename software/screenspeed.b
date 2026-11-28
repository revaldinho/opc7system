// screenspeed.b - speed of the OPC7 system's text screen (needs VIDEO 1). Reads a number n (the tests are
// repeated n times: 1 in simulation, some hundreds on the board), then sends a letter to the UART before
// each test and one after the last, so that the time between two letters is a test's (+ a constant, small
// against the test). Counts per repetition are below. The letters are the only output.
//   A  wrch by the ROM call (TXT OUTPUT), 640 characters (10 lines, return, no new line)
//   B  the same through the SCREEN: stream
//   C  the same through the NIL: stream (the streams' own cost)
//   D  10 full lines through SCREEN: at the bottom of the screen (640 characters, 10 scrolls)
//   E  10 lines by writef through SCREEN: (36 characters each), at the bottom
//   F  10 scrolls        G  10 clears        H  1000 plots        I  10 lines of 200 pixels by drawline
//   J  an empty loop of 640 (the loop's own cost)
GET "libhdr"
GET "opc7sys"

LET mark(ch) BE sawrch(ch)

AND readnum() = VALOF                  // digits up to the end of the line
{ LET n, ch = 0, rdch()
  WHILE '0' <= ch <= '9' DO { n := 10 * n + ch - '0'; ch := rdch() }
  RESULTIS n
}

AND start() = VALOF
{ LET n, screen, nil = 0, 0, 0
  initstreams()
  n := readnum()
  IF n < 1 DO n := 1
  screen, nil := findoutput("SCREEN:"), findoutput("NIL:")
  scrcursor(FALSE)
  scrclear()
  mark('A')
  FOR r = 1 TO n FOR l = 1 TO 10 DO
  { FOR i = 1 TO 64 DO sys(Sys_ext, TXT_OUTPUT, 'x')
    sys(Sys_ext, TXT_OUTPUT, 13)
  }
  mark('B')
  selectoutput(screen)
  FOR r = 1 TO n FOR l = 1 TO 10 DO
  { FOR i = 1 TO 64 DO wrch('x')
    wrch(13)
  }
  mark('C')
  selectoutput(nil)
  FOR r = 1 TO n FOR l = 1 TO 10 DO
  { FOR i = 1 TO 64 DO wrch('x')
    wrch(13)
  }
  mark('D')
  selectoutput(screen)
  scrgoto(0, 31)
  FOR r = 1 TO n FOR l = 1 TO 10 DO
  { FOR i = 1 TO 64 DO wrch('x')
    wrch('*n')
  }
  mark('E')
  FOR r = 1 TO n FOR l = 1 TO 10 DO writef("line %i4 of some text, hex %x8*n", l, r)
  mark('F')
  FOR r = 1 TO n FOR l = 1 TO 10 DO scrscroll()
  mark('G')
  FOR r = 1 TO n FOR l = 1 TO 10 DO scrclear()
  mark('H')
  FOR r = 1 TO n FOR x = 1 TO 500 DO { plot(x, 10, TRUE); plot(x, 20, TRUE) }
  mark('I')
  FOR r = 1 TO n FOR l = 1 TO 10 DO drawline(10, 10 * l, 209, 10 * l + 50, TRUE)
  mark('J')
  FOR r = 1 TO n FOR l = 1 TO 10 FOR i = 1 TO 64 LOOP
  mark('K')
  selectoutput(findoutput("UART:"))
  wrch('*n')
  RESULTIS 0
}
