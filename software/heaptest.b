// heaptest.b - heap.b's getvec and freevec (04/12/2026): too big gives 0; 3000 random gets and frees,
// each vector filled with a pattern of its own and checked before it is freed (so overlaps show); all
// freed must leave one free block as big as the arena again (the merging); then getvec until it gives 0,
// and all freed again.
GET "libhdr"
GET "opc7sys"
GLOBAL { seed: ug2; live: ug2 + 1; sizes: ug2 + 2; bad: ug2 + 3 }
MANIFEST { slots = 200 }

LET rnd(n) = VALOF { seed := seed * 1103515245 + 12345; RESULTIS ((seed >> 8) & #xFFFFFF) REM n }

AND fill(v, upb, k) BE FOR i = 0 TO upb DO v!i := k * #x10001 + i
AND check(v, upb, k) BE FOR i = 0 TO upb UNLESS v!i = k * #x10001 + i DO
{ IF bad < 5 DO writef("slot %n word %n: %x8, expected %x8*n", k, i, v!i, k * #x10001 + i)
  bad := bad + 1
}

LET start() = VALOF
{ LET l = VEC slots
  LET s = VEC slots
  LET free0, max0, gets, frees, fails, n = 0, 0, 0, 0, 0, 0
  initstreams()
  writes("heaptest*n")
  live, sizes, seed, bad := l, s, 12345, 0
  FOR i = 0 TO slots DO live!i := 0
  free0, max0 := heapfree(), maxvec()
  writef("free at the start: %s*n", max0 = free0 - 2 -> "one block", "MORE THAN ONE BLOCK")
  writef("getvec(free + 10): %s*n", getvec(free0 + 10) = 0 -> "0, as it should be", "NOT 0")
  writef("getvec(-1): %s*n", getvec(-1) = 0 -> "0, as it should be", "NOT 0")
  FOR k = 1 TO 3000 DO
  { LET i = rnd(slots)
    TEST live!i
    THEN { check(live!i, sizes!i, i); freevec(live!i); live!i := 0; frees := frees + 1 }
    ELSE { LET upb = rnd(8) = 0 -> rnd(4000), rnd(40)
           LET v = getvec(upb)
           TEST v THEN { fill(v, upb, i); live!i, sizes!i := v, upb; gets := gets + 1 }
           ELSE fails := fails + 1
         }
  }
  writef("3000 steps: %n gets, %n frees, %n refused*n", gets, frees, fails)
  FOR i = 0 TO slots IF live!i DO { check(live!i, sizes!i, i); freevec(live!i); live!i := 0 }
  writef("all freed: %s*n", heapfree() = free0 & maxvec() = max0 -> "one block again, as at the start", "NOT AS AT THE START")
  // until it runs out: vectors of 1000 words
  n := 0
  { LET v = getvec(999)
    UNLESS v BREAK
    v!0 := live!0; live!0 := v           // a list through their first words
    n := n + 1
  } REPEAT
  writef("getvec(999) until 0: %s*n", n * 1001 <= free0 & free0 - n * 1001 < 1001 -> "the arena filled", "WRONG")
  WHILE live!0 DO { LET v = live!0; live!0 := v!0; freevec(v) }
  writef("all freed: %s*n", heapfree() = free0 & maxvec() = max0 -> "one block again", "NOT AS AT THE START")
  writef("%s*n", bad = 0 -> "PASS", "FAIL")
  RESULTIS 0
}
