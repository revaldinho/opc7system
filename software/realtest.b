// realtest.b - checks ../system/firmware/opc7sys_real.s (realadd, realmul, realdiv, realint, realsqr, realnorm: reals on the
// multiply/divide unit, 21/12/2026) against BASIC's own BCPL versions, which are copied here from basic.b
// (rnorm, rintsw, raddsw, rmulsw, rdivsw, fsqrsw, sq64): every result the same to the last bit, for random operands and
// for awkward ones (mantissas near a power of two, equal or nearly equal numbers, every alignment shift,
// exponents near the limits, zeros). Without the unit it only says so.
// sysrun-asm: opc7sys_real
GET "libhdr"
GET "opc7sys"
MANIFEST { signbit = #x80000000; trials = 6000 }
STATIC { rm = 0; re = 0; rs = 0; big = 0; seed = 12345; sr = 0; bad = 0; nbig = 0; nzero = 0 }

LET ult(a, b) = (a NEQV signbit) < (b NEQV signbit)
AND rex(r) = (r!1 >> 1) - 1024
AND rsg(r) = r!1 & 1
AND error(n, s) BE big := TRUE                         // (only "Too big" can happen here)
AND mkreal() = VALOF                                   // as basic.b's, but always into sr, and big set if too big
{ big := FALSE
  TEST rm = 0 | re < -1000 THEN sr!0, sr!1 := 0, 0
  ELSE { IF re > 1000 DO big := TRUE
         sr!0, sr!1 := rm, (re + 1024) << 1 | rs
       }
  RESULTIS sr
}
AND rnorm(hi, lo, e, s) BE
{ IF hi >= 0 DO                                        // (usually its top bit is set already)
  { IF hi = 0 DO
    { IF lo = 0 DO { rm, re, rs := 0, 0, 0; RETURN }
      hi, lo, e := lo, 0, e - 32
    }
    IF (hi >> 16) = 0 DO hi, lo, e := hi << 16 | lo >> 16, lo << 16, e - 16
    IF (hi >> 24) = 0 DO hi, lo, e := hi << 8 | lo >> 24, lo << 8, e - 8
    IF (hi >> 28) = 0 DO hi, lo, e := hi << 4 | lo >> 28, lo << 4, e - 4
    IF (hi >> 30) = 0 DO hi, lo, e := hi << 2 | lo >> 30, lo << 2, e - 2
    WHILE hi >= 0 DO hi, lo, e := hi << 1 | lo >> 31, lo << 1, e - 1
  }
  IF lo < 0 DO
  { hi := hi + 1
    IF hi = 0 DO hi, e := signbit, e + 1
  }
  rm, re, rs := hi, e, s
}
AND rintsw(n) = VALOF                                 // (rnorm's work, without the low word)
{ LET e = 32
  rs := 0
  IF n = 0 DO { rm, re := 0, 0; RESULTIS mkreal() }
  IF n < 0 DO n, rs := -n, 1                           // (-minint is minint: 2^31 unsigned)
  IF (n >> 16) = 0 DO n, e := n << 16, e - 16
  IF (n >> 24) = 0 DO n, e := n << 8, e - 8
  IF (n >> 28) = 0 DO n, e := n << 4, e - 4
  IF (n >> 30) = 0 DO n, e := n << 2, e - 2
  IF n >= 0 DO n, e := n << 1, e - 1
  rm, re := n, e
  RESULTIS mkreal()
}
AND raddsw(a, b, neg) = VALOF                            // a + b, or a - b if neg is 1
{ LET ma, ea, sa = a!0, (a!1 >> 1) - 1024, a!1 & 1  // (rex and rsg, in place: this is the hot one)
  LET mb, eb, sb = b!0, (b!1 >> 1) - 1024, b!1 & 1 NEQV neg
  IF mb = 0 DO { rm, re, rs := ma, ea, sa; RESULTIS mkreal() }
  IF ma = 0 DO { rm, re, rs := mb, eb, sb; RESULTIS mkreal() }
  IF ea < eb | ea = eb & (ma NEQV signbit) < (mb NEQV signbit) DO   // a the larger
  { LET t = ma
    ma, mb := mb, t
    t := ea; ea, eb := eb, t
    t := sa; sa, sb := sb, t
  }
  { LET d, bh, bl = ea - eb, 0, 0
    TEST d = 0 THEN bh := mb
    ELSE TEST d < 32 THEN bh, bl := mb >> d, mb << (32 - d)
    ELSE IF d < 64 DO bl := mb >> (d - 32)
    TEST sa = sb THEN
    { LET h = ma + bh
      TEST (h NEQV signbit) < (ma NEQV signbit) THEN rnorm(h >> 1 | signbit, bl >> 1 | h << 31, ea + 1, sa)
      ELSE rnorm(h, bl, ea, sa)
    }
    ELSE rnorm(ma - bh - (bl ~= 0 -> 1, 0), -bl, ea, sa)
  }
  RESULTIS mkreal()
}
AND rmulsw(a, b) = VALOF
{ LET ma, mb = a!0, b!0
  IF ma = 0 | mb = 0 DO { rm := 0; RESULTIS mkreal() }
  { LET a1, a0, b1, b0 = ma >> 16, ma & #xFFFF, mb >> 16, mb & #xFFFF
    LET p0, p1, p2, p3 = a0 * b0, a0 * b1, a1 * b0, a1 * b1
    LET mid = p1 + p2
    LET c1 = ult(mid, p1) -> #x10000, 0
    LET lo = p0 + (mid << 16)
    LET c2 = ult(lo, p0) -> 1, 0
    rnorm(p3 + (mid >> 16) + c1 + c2, lo, rex(a) + rex(b), rsg(a) NEQV rsg(b))
  }
  RESULTIS mkreal()
}
AND rdivsw(a, b) = VALOF            // ma * 2^33 / mb, 34 bits: a bit, then three 16-bit digits (Knuth's
{ LET ma, mb = a!0, b!0           // algorithm D: each digit estimated from mb's top half, then corrected
  LET top, hi, lo, r, b1, b0 = 0, 0, 0, ma, mb >> 16, mb & #xFFFF    // at most twice), shifted down by 15
  IF mb = 0 DO error(18, "Division by zero")
  IF ma = 0 DO { rm := 0; RESULTIS mkreal() }
  UNLESS ult(ma, mb) DO top, r := 1, ma - mb           // (then r < mb throughout)
  FOR k = 1 TO 3 DO
  { LET rh, rl = r >> 16, r << 16                      // r * 2^16, 48 bits
    LET q = ((r >> 1) / b1) << 1                       // r / b1 (unsigned)
    LET t0, t1, ph, pl = ?, ?, ?, ?
    IF r - q * b1 >= b1 DO q := q + 1
    IF q > #xFFFF DO q := #xFFFF
    t0, t1 := q * b0, q * b1                           // q * mb, 48 bits
    pl := t0 + (t1 << 16)
    ph := (t1 >> 16) + (ult(pl, t0) -> 1, 0)
    WHILE ph > rh | ph = rh & ult(rl, pl) DO
    { IF ult(pl, mb) DO ph := ph - 1
      pl, q := pl - mb, q - 1
    }
    r := rl - pl
    hi := hi << 16 | lo >> 16
    lo := lo << 16 | q
  }
  hi := hi | top << 16                                 // the 49-bit quotient: top, hi (16 bits), lo
  rnorm(hi >> 15, lo >> 15 | hi << 17, rex(a) - rex(b) + 31, rsg(a) NEQV rsg(b))
  RESULTIS mkreal()
}
AND fsqrsw(x) = VALOF
{ LET v = VEC 1
  LET m, ep = x!0, rex(x) - 32
  LET hi, lo, s, rem, q, r, er, dh, dl = m, 0, 0, 0, 0, 0, ep / 2 + 16, 0, 0
  IF m = 0 RESULTIS x
  IF rsg(x) DO error(21, "-ve root")
  IF (ep & 1) ~= 0 DO hi, lo, er := m >> 1, m << 31, (ep - 31) / 2 + 32
  FOR i = 30 TO 0 BY -2 DO
  { LET t = ?
    rem, s := rem << 2 | ((hi >> i) & 3), s << 1
    t := s + s + 1
    IF rem >= t DO rem, s := rem - t, s + 1
  }
  rem := rem << 15 | lo >> 17                          // rem * 2^32 + lo, over 2s * 2^16
  q := ((rem >> 1) / s) << 1                           // (unsigned)
  IF rem - q * s >= s DO q := q + 1
  IF q > #xFFFF DO q := #xFFFF
  r := s << 16 | q
  sq64(r, v)
  WHILE ult(hi, v!0) | v!0 = hi & ult(lo, v!1) DO { r := r - 1; sq64(r, v) }
  dl, dh := lo - v!1, hi - v!0 - (ult(lo, v!1) -> 1, 0)  // N - r^2 (33 bits)
  IF dh > (r >> 31) | dh = (r >> 31) & ult(r << 1, dl) DO   // > 2r: r one too small
  { r := r + 1; sq64(r, v)
    dl, dh := lo - v!1, hi - v!0 - (ult(lo, v!1) -> 1, 0)
  }
  IF dh > 0 | ult(r, dl) DO r := r + 1
  TEST r = 0 THEN rm, re := signbit, er + 1 ELSE rm, re := r, er   // (rounded up to 2^32)
  rs := 0
  RESULTIS mkreal()
}
AND sq64(r, v) BE                                      // r * r (unsigned) into v!0 (high), v!1
{ LET a1, a0 = r >> 16, r & #xFFFF
  LET p0, p1 = a0 * a0, a0 * a1
  LET mid = p1 + p1
  LET lo = p0 + (mid << 16)
  v!0 := a1 * a1 + (mid >> 16) + (ult(mid, p1) -> #x10000, 0) + (ult(lo, p0) -> 1, 0)
  v!1 := lo
}

AND rnd() = VALOF                                      // xorshift, 32 bits
{ seed := seed NEQV (seed << 13)
  seed := seed NEQV (seed >> 17)
  seed := seed NEQV (seed << 5)
  RESULTIS seed
}
AND mant() = VALOF SWITCHON rnd() & 7 INTO
{ CASE 0: RESULTIS signbit
  CASE 1: RESULTIS #xFFFFFFFF
  CASE 2: RESULTIS signbit | (rnd() & 3)
  CASE 3: RESULTIS #xFFFFFFFC | (rnd() & 3)
  CASE 4: RESULTIS signbit | (rnd() & #x7FFF0000)
  DEFAULT: RESULTIS signbit | rnd()
}
AND pick(a, b, i) BE                                   // the i-th pair of operands
{ LET k, ea, eb = i & 7, 0, 0
  a!0, b!0 := mant(), mant()
  TEST k = 0 THEN ea, eb := (rnd() & 2047) - 1024, (rnd() & 2047) - 1024
  ELSE TEST k = 1 THEN ea, eb := (rnd() & 1023) - 512, (rnd() & 1023) - 512
  ELSE ea, eb := (rnd() & 255) - 128, 0
  IF k >= 2 DO eb := ea + (i / 8) MOD 141 - 70         // every shift from -70 to 70
  IF k = 7 DO { eb := ea + (rnd() & 1); IF (rnd() & 1) = 0 DO b!0 := a!0 + (rnd() & 1) | signbit }
  IF ea < -1000 DO ea := -1000
  IF ea > 1000 DO ea := 1000
  IF eb < -1000 DO eb := -1000
  IF eb > 1000 DO eb := 1000
  a!1, b!1 := (ea + 1024) << 1 | (rnd() & 1), (eb + 1024) << 1 | (rnd() & 1)
  IF i MOD 97 = 0 DO a!0, a!1 := 0, 0
  IF i MOD 89 = 0 DO b!0, b!1 := 0, 0
}
AND check(name, a, b, r, rc) BE                        // r and rc against sr and big
{ TEST big THEN { nbig := nbig + 1; IF rc ~= 0 RETURN }
  ELSE { IF sr!0 = 0 DO nzero := nzero + 1; IF rc = 0 & r!0 = sr!0 & r!1 = sr!1 RETURN }
  bad := bad + 1
  IF bad <= 20 DO writef("%s %x8 %x4, %x8 %x4: %x8 %x4 (%n), not %x8 %x4 (%n)*n",
                         name, a!0, a!1, b!0, b!1, r!0, r!1, rc, sr!0, sr!1, big)
}
AND start() = VALOF
{ LET a = VEC 1 AND b = VEC 1 AND r = VEC 1 AND v = VEC 1
  LET rc = 0
  initstreams()
  sr := v
  IF (inw(io_mdcst) >> 16) ~= #x4D44 DO { writes("realtest: no multiply/divide unit*n"); RESULTIS 0 }
  FOR i = 1 TO trials DO
  { LET n = ?
    pick(a, b, i)
    raddsw(a, b, 0); rc := realadd(a, b, r, 0); check("add", a, b, r, rc)
    raddsw(a, b, 1); rc := realadd(a, b, r, 1); check("sub", a, b, r, rc)
    rmulsw(a, b);    rc := realmul(a, b, r);    check("mul", a, b, r, rc)
    IF b!0 ~= 0 DO { rdivsw(a, b); rc := realdiv(a, b, r); check("div", a, b, r, rc) }
    IF a!0 ~= 0 DO
    { a!1 := a!1 & ~1
      fsqrsw(a);     rc := realsqr(a, r);       check("sqr", a, b, r, rc)
      b!0, b!1 := a!0, a!1                             // and of squares, exact and nearly
      IF realmul(a, b, r) = 0 & r!0 ~= 0 DO
      { a!0, a!1 := r!0 + (rnd() & 3) - 1 | signbit, r!1
        fsqrsw(a);   rc := realsqr(a, r);       check("sqr", a, b, r, rc)
      }
    }
    n := rnd() >> (i & 31)
    IF (i & 32) ~= 0 DO n := -n
    IF i < 4 DO n := i = 1 -> 0, i = 2 -> minint, maxint
    a!0, a!1 := n, 0
    rintsw(n);       rc := realint(n, r);       check("int", a, b, r, rc)
    { LET hi, lo = rnd() >> (rnd() & 31), rnd() >> (rnd() & 31)   // a 64-bit integer: every length
      IF (i & 3) = 0 DO hi := 0
      IF (i & 7) = 1 DO lo := -1 - (rnd() & 1)                   // (rounding up, and carrying)
      IF i < 4 DO hi, lo := 0, i = 1 -> 0, i = 2 -> 1, -1
      a!0, a!1, b!0, b!1 := hi, 0, lo, 0
      rnorm(hi, lo, 64, 0); mkreal(); rc := realnorm(hi, lo, r); check("norm", a, b, r, rc)
    }
  }
  writef("realtest: %n operand pairs, %n wrong; %n results too big, %n zero*n", trials, bad, nbig, nzero)
  RESULTIS 0
}
