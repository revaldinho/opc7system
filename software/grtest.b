// grtest.b - the ROM's graphics pen, fills and screen modes (05/12/2026; ../doc/jumpblock.md): each check
// prints its name and ok, or what it got and what it should have been
GET "libhdr"
GET "opc7sys"

STATIC { fails = 0 }

LET check(name, got, want) BE
{ TEST got = want THEN writef("%s ok*n", name)
  ELSE { writef("%s: %n, not %n*n", name, got, want); fails := fails + 1 }
}

// the pixels set from x0, y0 to x1, y1 (inclusive)
AND count(x0, y0, x1, y1) = VALOF
{ LET n = 0
  FOR y = y0 TO y1 FOR x = x0 TO x1 DO n := n + point(x, y)
  RESULTIS n
}

// filltri(v) against its edges drawn as lines, each row filled from the least x set to the greatest
AND spans(v) = VALOF
{ LET want = 0
  scrsetmode(0)
  drawline(v!0, v!1, v!2, v!3, TRUE); drawline(v!2, v!3, v!4, v!5, TRUE); drawline(v!4, v!5, v!0, v!1, TRUE)
  FOR y = 0 TO 100
  { LET lo, hi = -1, -1
    FOR x = 0 TO 100 IF point(x, y) DO { IF lo < 0 DO lo := x; hi := x }
    IF lo >= 0 DO want := want + hi - lo + 1
  }
  scrsetmode(0)
  filltri(v, TRUE)
  IF count(0, 0, 100, 100) = want RESULTIS TRUE
  writef("(%n pixels, not %n) ", count(0, 0, 100, 100), want)
  RESULTIS FALSE
}

LET start() = VALOF
{ LET v = VEC 5
  LET colour = (inw(#x46) & 255) > 1
  initstreams()
  sys(Sys_ext, CON_SET_OUTPUT, 1)                    // its report to the UART alone: the screen is what it
                                                     // counts pixels on (22/12/2026: g gives both now)
  check("mode info 0", scrmodeinfo(0, v), TRUE)
  check("width", v!0, 512); check("height", v!1, 256); check("bits", v!2, 1)
  check("mode info 1", scrmodeinfo(1, v), colour)                 // (the ULX3S's colour display has it: colrom.b)
  check("set mode 1", scrsetmode(1), colour)
  check("set mode 0", scrsetmode(0), TRUE)
  check("get mode", scrgetmode(), 0)
  check("cleared", count(0, 0, 511, 255), 0)

  // the pen: colour 1 or 0 with each action, on a set pixel (10, 10) and a clear one (11, 10)
  { LET a = TABLE 0, 0, 1, 1, 2, 2, 3, 3, 4, 5      // actions
    LET c = TABLE 1, 0, 1, 0, 1, 0, 1, 0, 1, 1      // colours
    LET s = TABLE 1, 0, 1, 1, 1, 0, 0, 1, 0, 1      // what the set pixel becomes
    LET z = TABLE 1, 0, 1, 0, 0, 0, 1, 0, 1, 0      // and the clear one
    FOR i = 0 TO 9 DO
    { plot(10, 10, TRUE); plot(11, 10, 0)
      setpen(c!i, a!i)
      plot(10, 10, 4); plot(11, 10, 4)
      writef("pen %n,%n: ", c!i, a!i)
      check("", point(10, 10) * 2 + point(11, 10), s!i * 2 + z!i)
    }
    callrom(GRA_GET_PEN)
    check("get pen colour", callrom(GRA_GET_PEN), 1)
    check("get pen action", callr2(), 5)
  }
  plot(10, 10, 0)

  // rectangles: inside the frame, clipped at the top left and at the bottom right, empty
  fillrect(100, 20, 30, 5, TRUE)
  check("rect", count(90, 10, 140, 30), 150)
  check("rect corners", point(100, 20) + point(129, 24) + point(99, 20) + point(130, 24) + point(100, 25), 2)
  fillrect(-5, -3, 10, 10, TRUE)
  check("rect clipped", count(0, 0, 10, 10), 35)
  fillrect(505, 250, 20, 20, TRUE)
  check("rect clipped 2", count(500, 245, 511, 255), 42)
  fillrect(200, 200, 0, 5, TRUE); fillrect(200, 200, 5, -1, TRUE)
  check("rect empty", count(195, 195, 210, 210), 0)
  fillrect(100, 20, 30, 5, 2)                           // inverted again: gone
  check("rect inverted", count(90, 10, 140, 30), 0)
  setpen(1, 3)
  fillrect(100, 20, 30, 5, 4); fillrect(110, 20, 10, 5, 4)
  check("rect pen EOR", count(90, 10, 140, 30), 100)
  setpen(1, 0)
  scrsetmode(0)

  // triangles: a right angle (its long edge on the diagonal), the same with its points in other orders,
  // flat (on a line), and one partly off the frame
  v!0, v!1, v!2, v!3, v!4, v!5 := 100, 100, 140, 100, 100, 140
  filltri(v, TRUE)
  check("triangle", count(90, 90, 150, 150), 861)
  { LET ok = TRUE
    FOR y = 90 TO 150 FOR x = 90 TO 150 UNLESS point(x, y) = (x >= 100 & y >= 100 & x + y <= 240 -> 1, 0) DO ok := FALSE
    check("triangle's pixels", ok, TRUE)
  }
  v!0, v!1, v!2, v!3, v!4, v!5 := 140, 100, 100, 140, 100, 100
  filltri(v, 0)
  check("triangle cleared", count(90, 90, 150, 150), 0)
  v!0, v!1, v!2, v!3, v!4, v!5 := 100, 140, 100, 100, 140, 100
  filltri(v, TRUE)
  check("triangle again", count(90, 90, 150, 150), 861)
  scrsetmode(0)
  v!0, v!1, v!2, v!3, v!4, v!5 := 10, 50, 30, 60, 50, 70
  check("flat triangle", spans(v), TRUE)
  v!0, v!1, v!2, v!3, v!4, v!5 := 30, 10, 70, 35, 5, 60
  check("any triangle", spans(v), TRUE)
  scrsetmode(0)
  v!0, v!1, v!2, v!3, v!4, v!5 := 500, -20, 530, 40, 480, 60
  filltri(v, TRUE)
  writef("triangle off the frame: %n pixels*n", count(400, 0, 511, 80))
  check("nothing outside it", count(0, 0, 470, 255) + count(471, 61, 511, 255), 0)

  // lines as before
  scrsetmode(0)
  drawline(0, 0, 511, 255, TRUE)
  check("line", count(0, 0, 511, 255), 512)
  writef("%n failed*n", fails)
  RESULTIS 0
}
