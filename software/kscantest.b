// kscantest.b - test of KM TEST KEY (14/12/2026): kscantest.ps2 types keys (through sys_tb.v's keyboard
// model) and the program waits for each step in turn: the key's state as KM TEST KEY reports it (its
// number: the PS/2 set 2 code, 0x80 + it for an extended key), with the other keys of the step as they
// must then be. Z, then Right (E0 74), then Z under the left Shift, then the right Shift; a number above
// 255 is refused. Prints PASS, or what it waited for in vain, FAIL.
GET "libhdr"
GET "opc7sys"

MANIFEST { k_z = #x1A; k_right = #xF4; k_lshift = #x12; k_rshift = #x59 }

LET held(k) = callrom(KM_TEST_KEY, k)

LET waitfor(what, k, state) = VALOF                  // TRUE once key k's state is state, in 20M cycles
{ LET t0 = inw(io_cycles)
  UNTIL held(k) = state DO
    IF inw(io_cycles) - t0 > 20000000 DO { writef("FAIL %s: key %x2 not %n*n", what, k, state); RESULTIS FALSE }
  RESULTIS TRUE
}

LET check(what, got, want) = VALOF
{ IF got = want RESULTIS TRUE
  writef("FAIL %s: %n, not %n*n", what, got, want)
  RESULTIS FALSE
}

LET start() = VALOF
{ LET ok = TRUE
  writes("kscantest*n")
  ok := check("nothing held", held(k_z) + held(k_right) + held(k_lshift), 0) & ok
  ok := check("not a key", held(256), 0) & ok
  ok := waitfor("Z down", k_z, 1) & ok
  ok := waitfor("Z up", k_z, 0) & ok
  ok := waitfor("Right down", k_right, 1) & ok
  ok := check("Right is not Z", held(k_z), 0) & ok
  ok := check("Right is not its code alone", held(#x74), 0) & ok   // (the keypad's 6)
  ok := waitfor("Right up", k_right, 0) & ok
  ok := waitfor("left Shift down", k_lshift, 1) & ok
  ok := waitfor("Z down under Shift", k_z, 1) & ok
  ok := check("Shift still down", held(k_lshift), 1) & ok
  ok := waitfor("Z up under Shift", k_z, 0) & ok
  ok := waitfor("left Shift up", k_lshift, 0) & ok
  ok := waitfor("right Shift down", k_rshift, 1) & ok
  ok := waitfor("right Shift up", k_rshift, 0) & ok
  sys(Sys_ext, KM_FLUSH, 0)                            // (the characters typed, z and Z)
  writes(ok -> "PASS*n", "FAIL*n")
  RESULTIS 0
}
