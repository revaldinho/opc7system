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
