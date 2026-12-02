# The BCPL compiler for the OPC7 system

A BCPL compiler that generates OPC7 code directly, instead of going through SIAL: Martin
Richards' front end (the BCPL distribution's `com/bcplsyn.b` and `com/bcpltrn.b`, producing
OCODE) with this directory's back end, tuned for the system's pipelined CPU (`../cpu/opc7hpcpu.v`).
The OPC repository's generic route (BCPL to SIAL, then `sial2opc.py`) stays the one for the other
OPC CPUs; this one is for this implementation.

| File | What it is |
|---|---|
| `bcplcgopc7.b` | the OCODE to OPC7 back end, a port of the ARMv7 one (`bcplcgarmv7.b`, D. J. Allerton, adapted by M. Richards); its header describes the calling convention |
| `opc7sched.py` | reorders each basic block of its output for the pipeline |
| `Makefile` | builds the compiler (`build/bcplopc7`, with cintsys) and `bcpllib` compiled by it (`build/bcpllib.sched.s`) |

`make` builds both (`BCPLROOT`: the BCPL distribution's `cintcode` directory, default
`~/bcpl/BCPL/cintcode`). A program goes:

1. `cintsys -c build/bcplopc7 prog.b to prog.cg.s noselst` (OCODE to OPC7 assembler)
2. `python3 opc7sched.py prog.cg.s prog.sched.s` (the pipeline's order)
3. `python3 ../opc/bcpl/sial2opc.py --opc7 -s <syslib> -s <platform> -g ../opc/bcpl/ext_sial.h
   -a prog.sched.s -a build/bcpllib.sched.s` (links them with the syslib and the global vector;
   `## REGARGS` in the compiler's output selects its `sys()`, `__sys_regargs`)

Code from the SIAL route can't be mixed with it (the calling conventions differ), so `bcpllib` is
compiled by it too. The runtime it needs is in the OPC repository's syslib
(`../opc/bcpl/opc7_syslib.s`): `__sys_regargs`, and helpers that keep r5-r8 (`__mul4`, `__div4`,
`__mod4`, `__gbyt4`, `__pbyt4`).

## What it does

- Arguments 1-3 in r1-r3, the result in r1; up to four locals in r5-r8 (register variables, kept
  across calls), chosen by a look-ahead over the function's OCODE.
- Register slaving (which registers hold which variables and constants), kept across labels
  reached only by forward jumps.
- `SWITCHON` as a jump table or a binary chop; inline multiply by a constant; division and `MOD`
  by a power of 2 as shifts.
- Leaf functions (no calls) keep their return address in r13 instead of the frame.
- The scheduler: list scheduling of each basic block with the pipeline's timing (a register is
  ready for an address, an immediate or a store 3 cycles after it is written), keeping register,
  memory and live-flag dependencies.

## Results (02/12/2026)

Measured on the OPC repository's 62 test programs (bcpltests and claude-tests, all output
correct) with the opc7hpcpu.v pipeline model (`sial_machine/cycles/opc7cyc.py`, outside both
repositories; the measuring scripts are in `sial_machine/cgopc7`), against the SIAL route with the
same syslib (OPC 3e3e6c8):

| Step | Cycles, total | Median | Instructions, total |
|---|---|---|---|
| 13/11/2026 (register variables, label merging...) | -31.1% | -19.4% | -25.9% |
| + the scheduler | -33.4% | -20.7% | -25.9% |
| + leaf functions | -37.2% | -21.3% | -28.5% |

Profiles showed where the rest goes: in the compiler's code, a value and its store with nothing
to put between them (`x := y + k`), and taken branches; the arithmetic-bound programs are limited
by the syslib's helpers, which both routes share.

Not yet used by the system's own build (`../system/sysrun.sh`), nor tested on the board.

## To do

- A fast path for `muldiv` in `__sys_regargs` (the OPC syslib): this convention's `sys()` saves
  r5-r8 and rebuilds the frame before `__sys`, which makes `muldiv`-heavy programs about 7%
  slower than on the SIAL route (tstmuldiv). Before comparing the fixed-point demos by route.
- The system's build: `CG=1` in `../system/sysrun.sh` and `sysall.sh`, then the suites, the
  display programs and the board, and the demos against `../doc/benchmarks.md`.
