// viddemo.b - demonstration of the OPC7 system's display from BCPL (24/11/2026; needs VIDEO 1): text through
// the streams, lines, a circle and the character set. Messages go to the UART too.
GET "libhdr"
GET "opc7sys"

// a circle by the midpoint method
LET circle(xc, yc, r) BE
{ LET x, y, d = r, 0, 1 - r
  WHILE x >= y DO
  { plot(xc + x, yc + y, TRUE); plot(xc - x, yc + y, TRUE)
    plot(xc + x, yc - y, TRUE); plot(xc - x, yc - y, TRUE)
    plot(xc + y, yc + x, TRUE); plot(xc - y, yc + x, TRUE)
    plot(xc + y, yc - x, TRUE); plot(xc - y, yc - x, TRUE)
    y := y + 1
    TEST d < 0 THEN d := d + 2 * y + 1
               ELSE { x := x - 1; d := d + 2 * (y - x) + 1 }
  }
}

AND start() = VALOF
{ LET screen, both = 0, 0
  initstreams()
  screen, both := findoutput("SCREEN:"), findoutput("BOTH:")
  scrcolours(7, 0, 0)
  scrclear()
  selectoutput(both)
  writef("OPC7 system: %n x %n display, %n x %n text*n", scr_w, scr_h, txt_w, txt_h)
  selectoutput(screen)
  writes("*nThe character set:*n")
  FOR i = 0 TO 255 DO scrdraw(i, 2 + i MOD 32, 4 + i / 32)
  scrgoto(0, 13)
  FOR i = 1 TO 8 DO writef("%i3 squared is %i5*n", i, i * i)
  // a frame, a fan of lines, circles
  drawline(290, 20, 510, 20, TRUE)
  drawline(290, 120, 510, 120, TRUE)
  drawline(290, 20, 290, 120, TRUE)
  drawline(510, 20, 510, 120, TRUE)
  FOR x = 290 TO 510 BY 20 DO drawline(290, 120, x, 20, TRUE)
  FOR r = 10 TO 50 BY 10 DO circle(400, 185, r)
  scrgoto(0, 30)
  selectoutput(both)
  writes("Demo finished*n")
  RESULTIS 0
}
