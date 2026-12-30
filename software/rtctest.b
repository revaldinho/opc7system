// rtctest.b - the calendar clock's calls, rtcget and rtcset (devices.b, 30/12/2026), on sys_tb.v's model of
// the ULX3S's MCP7940N (mcp7940_model.v): not set at first; set, then read back (the model's time stands
// still), the weekday too; dates refused; a leap day.
GET "libhdr"
GET "opc7sys"

LET show(v) BE
{ writef("%n-%z2-%z2 %z2:%z2:%z2 ", v!0, v!1, v!2, v!3, v!4, v!5)
  TEST 0 <= v!6 <= 6 THEN FOR i = 1 TO 3 DO wrch("SunMonTueWedThuFriSat"%(v!6 * 3 + i)) ELSE wrch('?')
  newline()
}

AND set(y, mo, d, h, mi, s) = VALOF
{ LET v = VEC 6
  v!0, v!1, v!2, v!3, v!4, v!5 := y, mo, d, h, mi, s
  RESULTIS rtcset(v)
}

LET start() = VALOF
{ LET v = VEC 6
  initstreams()
  writes("rtctest*n")
  writef("not set: rtcget %s*n", rtcget(v) -> "TRUE", "FALSE")
  writef("rtcset 2026-12-30 14:31:05: %s*n", set(2026, 12, 30, 14, 31, 5) -> "TRUE", "FALSE")
  TEST rtcget(v) THEN show(v) ELSE writes("rtcget FALSE*n")
  writef("rtcset 2026-13-01: %s*n", set(2026, 13, 1, 0, 0, 0) -> "TRUE", "FALSE")
  writef("rtcset 1999-12-31: %s*n", set(1999, 12, 31, 0, 0, 0) -> "TRUE", "FALSE")
  writef("rtcset 2024-02-29 23:59:58: %s*n", set(2024, 2, 29, 23, 59, 58) -> "TRUE", "FALSE")
  TEST rtcget(v) THEN show(v) ELSE writes("rtcget FALSE*n")
  set(2000, 1, 1, 0, 0, 0)
  TEST rtcget(v) THEN show(v) ELSE writes("rtcget FALSE*n")
  RESULTIS 0
}
