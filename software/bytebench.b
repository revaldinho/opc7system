// bytebench.b - the cost of byte access on OPC7 (05/12/2026): cycles an access (by the cycle
// counter), for a word, a byte by the syslib's __gbyt4/__pbyt4 (a variable byte number), a
// byte with a constant byte number (the compiler's ld and bperm), and (v + k>>2)!0: a stand-in
// for a byte extract with the byte number in a register, which would be that and one bperm-like
// instruction. Each loop's body is 8 of them, k counting; the empty loop's time is taken off.
GET "libhdr"
GET "opc7sys"

MANIFEST { n = 2000 }

LET start() = VALOF
{ LET v = getvec(300)
  LET x, t0, base = 0, 0, 0
  FOR i = 0 TO 300 DO v!i := i * #x01030507

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    x := x + k; k := k + 1; x := x + k; k := k + 1; x := x + k; k := k + 1; x := x + k; k := k + 1
    x := x + k; k := k + 1; x := x + k; k := k + 1; x := x + k; k := k + 1; x := x + k; k := k + 1
  }
  base := inw(io_cycles) - t0
  writef("empty loop    %n cycles (x %n)*n", base, x & 7)

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    x := x + v!k; k := k + 1; x := x + v!k; k := k + 1; x := x + v!k; k := k + 1; x := x + v!k; k := k + 1
    x := x + v!k; k := k + 1; x := x + v!k; k := k + 1; x := x + v!k; k := k + 1; x := x + v!k; k := k + 1
  }
  show("v!k", inw(io_cycles) - t0 - base, x)

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    x := x + v%k; k := k + 1; x := x + v%k; k := k + 1; x := x + v%k; k := k + 1; x := x + v%k; k := k + 1
    x := x + v%k; k := k + 1; x := x + v%k; k := k + 1; x := x + v%k; k := k + 1; x := x + v%k; k := k + 1
  }
  show("v%k", inw(io_cycles) - t0 - base, x)

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    x := x + v%3; k := k + 1; x := x + v%3; k := k + 1; x := x + v%3; k := k + 1; x := x + v%3; k := k + 1
    x := x + v%3; k := k + 1; x := x + v%3; k := k + 1; x := x + v%3; k := k + 1; x := x + v%3; k := k + 1
  }
  show("v%3", inw(io_cycles) - t0 - base, x)

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    x := x + (v + (k >> 2))!0; k := k + 1; x := x + (v + (k >> 2))!0; k := k + 1
    x := x + (v + (k >> 2))!0; k := k + 1; x := x + (v + (k >> 2))!0; k := k + 1
    x := x + (v + (k >> 2))!0; k := k + 1; x := x + (v + (k >> 2))!0; k := k + 1
    x := x + (v + (k >> 2))!0; k := k + 1; x := x + (v + (k >> 2))!0; k := k + 1
  }
  show("(v+k>>2)!0", inw(io_cycles) - t0 - base, x)

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    v!k := x + k; k := k + 1; v!k := x + k; k := k + 1; v!k := x + k; k := k + 1; v!k := x + k; k := k + 1
    v!k := x + k; k := k + 1; v!k := x + k; k := k + 1; v!k := x + k; k := k + 1; v!k := x + k; k := k + 1
  }
  show("v!k :=", inw(io_cycles) - t0 - base, x)

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    v%k := x + k; k := k + 1; v%k := x + k; k := k + 1; v%k := x + k; k := k + 1; v%k := x + k; k := k + 1
    v%k := x + k; k := k + 1; v%k := x + k; k := k + 1; v%k := x + k; k := k + 1; v%k := x + k; k := k + 1
  }
  show("v%k :=", inw(io_cycles) - t0 - base, x)

  t0 := inw(io_cycles)
  FOR i = 1 TO n DO
  { LET k = i & 255
    v%3 := x + k; k := k + 1; v%3 := x + k; k := k + 1; v%3 := x + k; k := k + 1; v%3 := x + k; k := k + 1
    v%3 := x + k; k := k + 1; v%3 := x + k; k := k + 1; v%3 := x + k; k := k + 1; v%3 := x + k; k := k + 1
  }
  show("v%3 :=", inw(io_cycles) - t0 - base, x)
  RESULTIS 0
}

AND show(name, c, x) BE
  writef("%s %n.%z2 cycles an access (x %n)*n", name, c / (8 * n), (c * 100 / (8 * n)) MOD 100, x & 7)
