// inttest.b - test of the interrupt controller, the counter/timers and the ROM's 1 kHz tick
// (26/11/2026). The loader starts the tick at reset: timer 1, source 1, counting sys_ticks. Here the
// tick's rate is checked against the cycle counter, timer 2 is run one-shot by polling (masked), and
// then periodic with its interrupt let through: the ROM has no handler for it, so it must mask it off.
// Then the syslib's calls on the tick (opc7sys_plat.s): sys(Sys_cputime), sys(Sys_delay, ms) and
// sys(Sys_platform). Prints to the UART.
GET "libhdr"
GET "opc7sys"
GLOBAL { bad: ug2 }

LET check(name, got, want) BE UNLESS got = want DO
{ writef("FAIL %s: %x8, expected %x8*n", name, got, want)
  bad := bad + 1
}

// wait until f() is non-zero or n cycles have passed; the result is f()'s last value
AND waitfor(f, n) = VALOF
{ LET t0 = inw(io_cycles)
  { LET v = f()
    IF v ~= 0 | inw(io_cycles) - t0 > n RESULTIS v
  } REPEAT
}

AND t2pending() = inw(io_intpend) & (1 << int_timer2)
AND remasked() = inw(io_intmask) = ((1 << int_timer1) | (1 << int_ps2))   // (= binds tighter than |)

LET start() = VALOF
{ LET khz, period, t0, t1, n0, n, d = 0, 0, 0, 0, 0, 0, 0
  initstreams()
  bad := 0
  khz := inw(io_clock)
  period := khz                               // cycles a tick (1 ms)
  IF khz <= 0 DO { writes("FAIL no clock*n"); RESULTIS 0 }
  writes("timer present*n")

  // the tick: five of them, timed by the cycle counter, within 5% and the polling's own time
  check("mask at start", inw(io_intmask), (1 << int_timer1) | (1 << int_ps2))
  check("timer 1 control", inw(io_t1ctl), 1)
  check("timer 1 period", inw(io_t1period), period)
  n0, t0 := !sys_ticks, inw(io_cycles)
  { IF !sys_ticks ~= n0 | inw(io_cycles) - t0 > 3 * period BREAK } REPEAT   // to the start of a tick
  n0, t0 := !sys_ticks, inw(io_cycles)
  { n := !sys_ticks                          // read once: with a fast tick another may come
    IF n - n0 >= 5 | inw(io_cycles) - t0 > 10 * period BREAK
  } REPEAT
  t1 := inw(io_cycles)
  check("ticks counted", n - n0, 5)
  d := t1 - t0 - 5 * period
  IF d < 0 DO d := -d
  UNLESS d < period / 20 + 500 DO writef("FAIL 5 ticks took %n cycles, expected %n*n", t1 - t0, 5 * period)
  writes("tick ok*n")

  // timer 2 one-shot, polled: one event, then it stops
  outw(io_t2period, 1000)
  outw(io_t2ctl, 3)
  check("one-shot event", waitfor(t2pending, 5000) ~= 0, TRUE)
  check("one-shot stopped", inw(io_t2ctl), 2)
  outw(io_intpend, 1 << int_timer2)
  check("event cleared", t2pending(), 0)
  waitfor(t2pending, 3000)
  check("no second event", t2pending(), 0)
  check("which (timer 2 masked)", inw(io_intwhich) = int_timer2, FALSE)
  check("uart tx room pending", (inw(io_intpend) >> int_uarttx) & 1, 1)
  writes("one-shot ok*n")

  // timer 2 periodic, its interrupt let through: the handler masks it off and leaves the tick
  outw(io_t2period, 2000)
  outw(io_t2ctl, 1)
  outw(io_intmask, (1 << int_timer1) | (1 << int_timer2) | (1 << int_ps2))
  waitfor(remasked, 10000)
  check("unhandled source masked", inw(io_intmask), (1 << int_timer1) | (1 << int_ps2))
  outw(io_t2ctl, 0)
  inw(io_cycles)                              // a moment for an event already on its way
  outw(io_intpend, 1 << int_timer2)
  n0 := !sys_ticks
  waitfor(t2pending, 2 * period)              // just a wait: the tick still counts
  check("tick after", !sys_ticks ~= n0, TRUE)
  writes("unhandled ok*n")

  // the syslib: cputime is the tick's count; a delay of 3 ms takes 3 ticks' cycles, within one tick
  n0 := sys(Sys_cputime)
  d := !sys_ticks - n0
  UNLESS 0 <= d <= 1 DO writef("FAIL cputime %n, ticks %n*n", n0, !sys_ticks)
  t0 := inw(io_cycles)
  sys(Sys_delay, 3)
  t1 := inw(io_cycles)
  d := t1 - t0 - 3 * period
  IF d < 0 DO d := -d
  UNLESS d <= period + 500 DO writef("FAIL delay 3 took %n cycles, expected %n*n", t1 - t0, 3 * period)
  check("platform", sys(Sys_platform), plat_opc7sys)
  writes("syslib ok*n")

  TEST bad = 0 THEN writes("PASS*n") ELSE writef("%n failed*n", bad)
  RESULTIS 0
}
