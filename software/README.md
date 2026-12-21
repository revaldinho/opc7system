# OPC7HP system software

BCPL programs for the OPC7HP system (`../system`). For now they are compiled to SIAL and translated
by `../opc/bcpl/sial2opc.py`, with the OPC7 syslib (`../opc/bcpl/opc7_syslib.s`) and this system's
platform part of it (`../system/firmware/opc7sys_plat.s`: the UART, and `sys(Sys_cputime)` and `sys(Sys_delay, ms)`
on the ROM's 1 kHz tick); `../system/sysrun.sh <prog>` builds `<prog>.sial` from here and runs it
in simulation. Assembler programs (`<prog>.s`) run the same way: `frametest` (the display's frame and
control register from the CPU) and `vidpat` (a test pattern that stays on the screen), both with
`VIDEO=1`; `coltest` tests the ULX3S's colour display (`../doc/colour.md`) with `VIDEO=2`.

BCPL programs with `GET "opc7sys"` (`opc7sys.h`) are linked with two modules by sysrun.sh:
- `streams.b`: standard BCPL's streams by name (`findoutput`, `selectoutput`, `findinput`...) over devices. It is
  generic, and takes over `wrch` and `rdch` through their globals when the program calls `initstreams()`.
- `devices.b`: this system's devices (`UART:`, `SCREEN:`, `BOTH:`, `NIL:`), I/O (`inw`, `outw`, block copies and
  fill) and the display (text position, colours, cursor on or off, characters, `plot`, `point`, `drawline`), through the boot ROM's
  jump block (`../doc/jumpblock.md`); `callrom(slot, ...)` makes any of its calls, whose slots are in `opc7sys_slots.h`
  (made by `../system/mkjump.py`).

`streamtest` tests them and the ROM routines, `viddemo` is a demonstration, and `screenspeed` times the screen
(a letter on the UART before each test; its input is the number of repetitions); all need `VIDEO=1`.
`kbtest` reads keys from the PS/2 keyboard (in simulation, the scan codes in `kbtest.ps2`, which `sys_tb.v`'s keyboard
model types; on the board, type them). `jbtest` tests the jump block's calls (with or without the display) and `jbint` (assembler) a program's own interrupt
handler; `wptest` (assembler) the write protection of the tables' RAM (I/O 0x32), `kscantest` KM TEST KEY (the keys held: `kscantest.ps2` presses and releases them), and `int2test` (assembler) the CPU's second interrupt line (source 8, I/O 0x33; `sys_tb.v` drives it from GPIO bit 30). `inttest` tests the interrupt controller, the timers and the ROM's 1 kHz tick (`sys_ticks`, milliseconds), with or without
the display; `TICK_KHZ=500 ../system/sysrun.sh` runs a program with a tick every 500 cycles. `sphere7` draws
the BBC Sphere demo with `drawline` and prints its time (`SIMARGS=+maxcycles=2000000000`: it runs 15M cycles).

`basic.b` is OPC7 BASIC, a BBC BASIC-like interpreter run from the CLI (`../doc/basic.md`), with its platform
part `basicplat.h`; its tests are in `basictests/` (`check.sh` compares them with Brandy natively, `check.sh stdin`
makes `basic.stdin` for `../system/sysrun.sh basic`).
A program with a line `// sysrun-asm: name` is linked with the assembler module `../system/firmware/name.s` and its
entries for the compiler in use, `name_cg.s` or `name_sial.s`. BASIC's is `opc7sys_real`, its real arithmetic on the
multiply/divide unit; `realtest` compares that with BASIC's BCPL versions, bit for bit.

A program with a list `<prog>.order` beside it has the routines named there put first in memory, in that order, by
`../system/reorder.py`, for the caches; the source keeps its own order. Only BASIC has one (`basic.order`).

`bytebench.b` times byte and word access in cycles (`../doc/benchmarks.md`).

The `.sial` files aren't kept in git: they are made from the `.b` files by the `Makefile` here (`cintsys -c
bcpl2sial`), which `../system/sysrun.sh` runs for a program and the streams modules it needs, when they are out
of date (a program's `.b`, or `opc7sys.h` or `opc7sys_slots.h`, newer). `make all` makes them all; `make clean`
removes them. A display program's frame can be seen as a picture: `VIDEO=1 SIMARGS=+frame ../system/sysrun.sh
<prog>` writes it to `frame.hex` in the program's work directory, and `../system/frame2png.py` makes a PNG of it.
