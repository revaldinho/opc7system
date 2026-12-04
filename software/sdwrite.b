// sdwrite.b - SD WRITE BLOCK from BCPL (04/12/2026, ../doc/storage.md step 6): the partition's last two
// blocks (free space on these images, and the last place a filesystem fills) are saved, written with
// patterns, read back and compared, written 64 times for the speed, then restored and checked; so the
// card ends as it started, which sdwrite.sdcheck confirms on the simulated card's image.
GET "libhdr"
GET "opc7sys"

LET rd32(buf, i) = buf%i | buf%(i+1)<<8 | buf%(i+2)<<16 | buf%(i+3)<<24

AND wr(b, v) = VALOF
{ UNLESS callrom(SD_WRITE_BLOCK, b, v) = 1 DO { writef("write %n: error %x3*n", b, callr2()); RESULTIS FALSE }
  RESULTIS TRUE
}
AND rd(b, v) = VALOF
{ UNLESS callrom(SD_READ_BLOCK, b, v) = 1 DO { writef("read %n: error %x3*n", b, callr2()); RESULTIS FALSE }
  RESULTIS TRUE
}
AND same(b, v, w) = VALOF
{ FOR i = 0 TO 127 UNLESS v!i = w!i DO
  { writef("block %n word %n: %x8, expected %x8*n", b, i, v!i, w!i); RESULTIS FALSE }
  RESULTIS TRUE
}

LET start() = VALOF
{ LET buf = VEC 127
  LET s1 = VEC 127
  LET s2 = VEC 127
  LET p = VEC 127
  LET last, t, ok = 0, 0, TRUE
  initstreams()
  writes("sdwrite*n")
  IF sys(Sys_ext, SD_INIT) = 0 DO { writef("no card: %x3*n", callr2()); RESULTIS 1 }
  UNLESS rd(0, buf) RESULTIS 1
  last := rd32(buf, 454) + rd32(buf, 458) - 1
  writef("the partition's last block, %n, and the one before*n", last)
  UNLESS rd(last, s1) & rd(last - 1, s2) RESULTIS 1
  FOR i = 0 TO 127 DO p!i := i * #x01010101 NEQV #xA5C3F00F
  UNLESS wr(last, p) RESULTIS 1
  FOR i = 0 TO 127 DO p!i := NOT (i * #x00010001)
  UNLESS wr(last - 1, p) RESULTIS 1
  UNLESS rd(last - 1, buf) RESULTIS 1
  ok := same(last - 1, buf, p)
  FOR i = 0 TO 127 DO p!i := i * #x01010101 NEQV #xA5C3F00F
  UNLESS rd(last, buf) RESULTIS 1
  ok := same(last, buf, p) & ok
  writef("patterns written and read back: %s*n", ok -> "the same", "DIFFERENT")
  t := sys(Sys_cputime)
  FOR k = 1 TO 64 DO { p!0 := k; UNLESS wr(last, p) RESULTIS 1 }
  t := sys(Sys_cputime) - t
  UNLESS rd(last, buf) RESULTIS 1
  ok := same(last, buf, p) & ok
  writef("64 writes in %n ms, %n KB/s*n", t, t = 0 -> 0, 32000 / t)
  UNLESS wr(last, s1) & wr(last - 1, s2) RESULTIS 1
  UNLESS rd(last, buf) RESULTIS 1
  ok := same(last, buf, s1) & ok
  UNLESS rd(last - 1, buf) RESULTIS 1
  ok := same(last - 1, buf, s2) & ok
  writef("restored: %s*n", ok -> "PASS", "FAIL")
  RESULTIS 0
}
