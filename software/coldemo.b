// coldemo.b - a picture in one of the colour display's modes (21/12/2026; ../doc/colour.md), left on the screen: text
// in each ink, a bar of each, lines, a filled triangle and rectangles by EOR. Needs VIDEO=2; its input is the mode
// (3 if none). In simulation: VIDEO=2 SIMARGS=+frame sysrun.sh coldemo, then frame2png.py frame.hex.
GET "libhdr"
GET "opc7sys"

LET start() = VALOF
{ LET v = VEC 5
  LET m, w, h, bpp, inks, cols = 0, 0, 0, 0, 0, 0
  initstreams()
  m := rdch() - '0'                                   // (the library has no readn)
  UNLESS 0 <= m <= 7 DO m := 3
  UNLESS scrsetmode(m) DO { writef("coldemo: no mode %n*n", m); RESULTIS 0 }
  scrmodeinfo(m, v)
  w, h, bpp := v!0, v!1, v!2
  inks, cols := 1 << bpp, w / 8
  scrgoto(0, 0)
  FOR i = 0 TO inks - 1 DO
  { callrom(TXT_SET_PEN, i); callrom(TXT_SET_PAPER, i = 0 -> inks - 1, 0)
    FOR k = 1 TO cols / inks DO callrom(TXT_OUTPUT_RAW, k = 1 -> 'A' + i, '0' + i REM 10)
  }
  callrom(TXT_SET_PEN, inks - 1); callrom(TXT_SET_PAPER, 0)
  scrgoto(0, 2); FOR i = 0 TO cols - 1 DO callrom(TXT_OUTPUT_RAW, 32 + i)
  FOR i = 0 TO inks - 1 DO { setpen(i, 0); fillrect(i * w / inks, 32, w / inks, h / 4, 4) }
  setpen(inks - 1, 0)
  FOR i = 0 TO 15 DO drawline(w / 2, h - 1, i * (w - 1) / 15, h / 2, 4)
  { LET t = VEC 5
    t!0, t!1, t!2, t!3, t!4, t!5 := w / 8, h - 10, w / 3, h / 2 + 10, w / 2 - 20, h - 30
    setpen(inks > 2 -> 1, 1, 0); filltri(t, 4)
  }
  setpen(inks - 1, 3)
  fillrect(w / 2 + 20, h / 2 + 20, w / 4, h / 4, 4); fillrect(w / 2 + 40, h / 2 + 40, w / 4, h / 4, 4)
  scrgoto(1, h / 8 - 2); callrom(TXT_SET_PEN, inks > 2 -> 2, 1)
  FOR i = 1 TO 9 DO callrom(TXT_OUTPUT_RAW, "Mode n, x"%i)
  writef("coldemo: mode %n, %n x %n, %n colours*n", m, w, h, inks)
  RESULTIS 0
}
