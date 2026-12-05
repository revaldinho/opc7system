# Benchmarks

Timings of the graphics demos, which are mostly fixed-point arithmetic through the syslib's
`muldiv` (`opc/bcpl/opc7_syslib.s`, `Sys_muldiv`), as a baseline for changes to the library and the
system. Each is run two ways:

- **Simulation:** `VIDEO=1 SDRAM=1 RATIO=2 MHZ=81 CAP_T=5 SIMARGS="+maxcycles=2000000000 +frame"
  ../system/sysrun.sh <prog>`, giving the cycles to the program's halt (`build/<dir>/sim.log`,
  including the loader's g and the program's start-up) and its printed runtime. The frame shows
  the drawing is unchanged: the MD5 and the pixels of its first 240 lines (`head -3840 frame.hex |
  md5sum`), leaving out the bottom two text rows, where the runtime is printed.
- **Board:** the Tang Nano 20K at 81 MHz, the loader bitstream (`build_sys.sh loader`), the program
  loaded by `sysload.py`, giving its printed runtime: `sys(Sys_cputime)` around the drawing, from the
  1 kHz tick.

The runtime is the program's own measure; the cycles include a fixed overhead (the loader's g, the
streams' set-up, printing the result) of about a millisecond (75,839,393 cycles are 936.3 ms at 81 MHz).

## Baseline (01/12/2026)

opc7system b50a2c1 (dragoncurves tidied), OPC submodule 426ee40 (the syslib split; muldiv as
before, not yet on mulstep/divstep). Simulation and board agree to the millisecond.

| Program | Cycles (simulation) | Runtime, simulation | Runtime, board | Lines 0-239: MD5, pixels |
|---|---|---|---|---|
| dragoncurves | 75,839,393 | 0.935 s | 0.935 s | e933c2e2b003..., 10,582 |
| sphere7 | 14,937,322 | 0.184 s | 0.184 s | 82e4ad689a6b..., 9,741 |

(dragoncurves before the tidy, 68c4c98: 134,952,993 cycles, 1.665 s, the same curve.)

## muldiv on mulstep and divstep (01/12/2026)

OPC submodule 3e3e6c8: Sys_muldiv in one routine (it was three, each saving registers), the
product from 16-bit halves with mulstep, the division with divstep, and `sys()` dispatching it
second. The drawings are unchanged.

| Program | Cycles (simulation) | Runtime, simulation | Runtime, board | Lines 0-239: MD5, pixels | Against the baseline |
|---|---|---|---|---|---|
| dragoncurves | 49,668,701 | 0.612 s | 0.612 s | e933c2e2b003..., 10,582 | 1.53 times faster |
| sphere7 | 10,135,050 | 0.124 s | 0.124 s | 82e4ad689a6b..., 9,741 | 1.48 times faster |

On the way (dragoncurves): the multiply and divide alone saved 10%, the smaller multiplier and the
earlier dispatch 2.6% more, and merging the routines most of the rest; skipping leading zero bytes
of the quotient made it slower (most quotients here are large), so it isn't in. A profile
(sampling the PC every 64 cycles) now shows muldiv's own work at 47% of dragoncurves' time, BCPL's
muldiv wrapper and the sys() call around it at 19%, BCPL's * (`__mul`) at 13.5% and the program and
the line drawing about 20%.

## The compiler (02/12/2026)

OPC submodule c0053f3 (the compiler's `sys()` reaching muldiv directly), opc7system 6b05bbe: the
same programs built both ways, the SIAL route (as above) and the system's own compiler (`CG=1`,
`../compiler`). The drawings are unchanged both ways.

| Program | Route | Cycles (simulation) | Runtime, simulation | Runtime, board |
|---|---|---|---|---|
| dragoncurves | SIAL | 49,481,015 | 0.610 s | 0.610 s |
| dragoncurves | compiler | 45,883,983 | 0.566 s | 0.566 s |
| sphere7 | SIAL | 10,238,770 | 0.126 s | 0.125 s |
| sphere7 | compiler | 9,379,119 | 0.115 s | 0.115 s |

The compiler is 7-8% faster on these (on the OPC tests overall, -37% of the pipeline's cycles:
`../compiler/README.md`). Before c0053f3 its `sys()` went through `__sys_regargs` and `__sys`,
saving r5-r8 on the stack, and the demos were 10-19% slower than on the SIAL route. The SIAL route
moved within 1% (muldiv's work is now a routine both entries call).

## Byte access: bext and bdep (05/12/2026)

`software/bytebench.b`: cycles an access by the cycle counter (CG build; the board, 81 MHz with the
SDRAM, agrees within 0.1 cycle except for word stores, 7.1). A string's characters are packed four
to a word, and BCPL's `v%k` was a call to the syslib's `__gbyt4` (a jump table on the byte number).

| Access | Before | Constant byte number inline (63cba21) | With bext and bdep |
|---|---|---|---|
| `v!k`, a word | 3.9 | 3.9 | 3.9 |
| `v%k` | 20.0 | 20.0 | 7.0 |
| `v%3` | 20.0 | 2.9 | 2.9 |
| `v%k := x` | 25.0 | 25.0 | 15.0 |
| `v%3 := x` | 25.0 | 10.1 | 10.1 |

The constant case is `ld` and `bperm`; the variable one `asr`, `asr`, `add`, `ld`, `bext` (the write:
`bdep` of 255 for a mask, `bdep` of the byte, `not`, `and`, `or`). BASIC with its program packed
(centiseconds, simulation at 54 MHz, CG): the loop 21 -> 18, `FNfib(15)` 14 -> 11, the sieve 18 -> 16,
against 17, 10 and 14 with a word a character, which it had used for speed and now needn't.

The CPU (`-nowidelut`, 15 seeds): Fmax median 97.7 -> 96.7 MHz, within the seeds' spread (88-102),
1397 -> 1461 LUT4s; the board build at 81 MHz: 91.9 MHz.

The SIAL route (sial2opc.py, OPC 87f3e60) then did the same inline, in place of calling the syslib's
`__gbyt` and `__pbyt`: `v%k` 14 -> 10 cycles, `v%k :=` 20 -> 14 (its locals are in memory, so its
word access is slower than the compiler's). BASIC built that way: 29/19/24 cs, against 28/17/23 with
its text a word a character. On the board the SIAL route's loops are bound by their stores to the
SDRAM, so bytebench's subtraction of the empty loop means little there.

## A 2-way instruction cache (05/12/2026)

After bext and bdep the CG builds of the demos were slower on the board than the SIAL ones, and than
before (sphere7 0.115 -> 0.130 s, dragoncurves 0.566 -> 0.693 s), though with plain RAM their cycles were
the same as before. The compiler's byte access inline had made the programs some 400 words longer, which
put the syslib's `__mul4` loop (0x30F8) exactly 0x2000 words above sphere7's `_cosine` and `_sine`
(0x10F8): in the 4K word direct mapped instruction cache they took each other's lines (`pcprof.py`:
`__mul4`'s loop 4.5% of the samples before, 9.4% after). So the instruction cache is now 2-way set
associative (`opc7_cache.v`'s WAYS 2, two ways of 2K words, the one not used last replaced), the same
4K words. Simulation at 81 MHz with the SDRAM (`ICWAYS=1` for the direct mapped cache), the pictures
unchanged:

| Program | Route | 1 way | 2 ways |
|---|---|---|---|
| sphere7 | compiler | 0.130 s | 0.110 s |
| sphere7 | SIAL | 0.122 s | 0.122 s |
| dragoncurves | compiler | 0.693 s | 0.551 s |
| dragoncurves | SIAL | 0.612 s | 0.604 s |
| BASIC: loop, `FNfib(15)`, sieve | compiler | 28, 12, 18 cs | 20, 12, 14 cs |
| BASIC: loop, `FNfib(15)`, sieve | SIAL | 49, 25, 36 cs | 32, 19, 27 cs |

Over the 59 suite programs no program takes more cycles (SIAL: -0.1% in all, the most p2divtest -4%;
compiler: -1.2% in all, ex7 -7%, des -6%). The board build (16 seeds placed for 81 MHz): median 82.5 MHz,
9 seeds meeting 81, against 80.5 and 6 for the direct mapped cache built the same day: no cost within the
seeds' spread. 35 block RAMs (the second way's tags: +1) and 4194 LUT4s (+270).

