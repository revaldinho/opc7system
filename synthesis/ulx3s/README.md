# The OPC7 system on the ULX3S

The ULX3S (v3.0.8: Lattice ECP5 LFE5U-85F-6, a W9825G6KH-6 SDRAM, 16 bits wide and 32 MB, an FTDI USB serial
port, a microSD slot), first brought up on 17/12/2026.

## Files

| | |
|---|---|
| `ulx3s_sys.v` | the board's top: the system (`../../system/hardware/opc7hsys.v`) with its clocks, reset, LEDs and buttons, and the colour display (`VIDEO` 2, two pixel clocks through a DCSC) and PS/2 on header J1 |
| `ulx3s_pll.v` | a clock from the 25 MHz oscillator |
| `ulx3s_sys.lpf`, `ulx3s_sdram.lpf` | the pins (from emard's `ulx3s_v20.lpf`; J1's wiring in `../../doc/wiring-ulx3s.md`) |
| `build_sys.sh` | builds the system's bitstream (below) |
| `region.py` | build_sys.sh's placement constraints for nextpnr (below) |
| `../seeds.py build/<prog>`, `../place.py build/<prog>/<run>.json` | the critical path of each nextpnr run (Fmax, logic and routing delays, length, ends), and where nextpnr placed each block RAM and hierarchy |
| `load.sh` | loads a bitstream into the FPGA's SRAM and waits for the serial port to come back |
| `boardtest/` | the first test: clock, PLL, the serial port, LEDs and buttons |
| `sdram_test/` | the SDRAM bring-up test (`../tangnano20k/sdram_test/sdram_test_core.v`) on this board |
| `ulx3s.lpf` | the CPU-only builds' pins (`../Makefile`, BOARD=ulx3s) |

Loading into SRAM leaves the flash (the factory design) alone, and the board goes back to it at power off.

To have the board start with the system, write its bitstream to the flash (not `load.sh`, which only loads SRAM):

    openFPGALoader -b ulx3s --dump-flash --file-size 4194304 factory.bin     # first, a copy of what is there (4 minutes)
    openFPGALoader -b ulx3s -f --unprotect-flash build/loader.sd/ulx3s_sys.bit

The flash comes write protected, so `--unprotect-flash` is needed. This replaces the factory design, which gives
the ESP32 the USB serial port (a `>>>` prompt there is the ESP32's: the FPGA has the factory design, not the
system). The system holds the ESP32 in reset, as they share the SD card.
To go back, write the copy in the same way (`openFPGALoader -b ulx3s -f --unprotect-flash factory.bin`; not tried).

## The system

    ./build_sys.sh loader                   # the boot loader in ROM, main memory in the SDRAM
    SD=1 ./build_sys.sh loader              # the SD card connected
    ./load.sh build/loader.sd/ulx3s_sys.bit

Then, from `../../system`, with `PORT=$(ls /dev/serial/by-id/*ULX3S*)` (the ttyUSB numbers move):
`sysload.py prog.hex --port $PORT`, or `sysboard.sh` for the test programs. The port disappears for a
second or two after each load.

- **Clock:** 60 MHz by default (`MHZ=50` for 50; both pass everything). The CPU, caches and SDRAM share one clock.
- **Main memory:** the low 1M words of the SDRAM, behind caches twice the Tang Nano's size (a 2-way 8K word
  instruction cache, an 8K word data cache: `IC_AW`, `DC_AW` 13), with an 8 word write buffer (`WB_DEPTH`; 4 on
  the Tang Nano).
  The SDRAM runs at the CPU's clock; a word is two 16-bit transfers (`sdram_ctrl.v`, `DQW` 16), and read
  data is captured 2.5 cycles after a READ, on the clock's falling edge (`CAP_NEG`). `sdram_test`
  measured the window at 60 MHz: valid from about 34 to 49 ns after the READ, the capture at 41.7.
  The refresh is 8192 rows in 64 ms.
- **The caches' tags** are in block RAM (`IC_TAGL`, `DC_TAGL` 0, since 18/12/2026). In distributed RAM (1)
  they were faster while a cache's wait chose the next fetch address (63 MHz against 55, medians of 16
  seeds). Now the waits only hold registers, and block RAM tags give 61.0 (60.4 with the SD card)
  against 62.4, but distributed RAM tags miss 60 MHz with the card (the best of 32 seeds 57.4).
- **The SD card** is connected only with `SD=1`: at power-on the ROM then boots `CLI.BIN` from it.
- **BRAM=1:** main memory in 64K words of block RAM instead (`sysload.py --ram-aw 16`).
- **Placement** (`region.py`, since 19/12/2026; `REGION=0` turns it off, and it is off with `BRAM=1`):
  nextpnr keeps the CPU, both caches and the memory system in one box between block RAM rows 22 and 46,
  beside the caches' block RAMs, and the boot ROM, the I/O ROM and the frame buffers to its left. Only
  flip-flops and RAMs are constrained (their names are reliable in the flat netlist; LUTs are named after
  arbitrary nets), and the LUTs follow them.
- **Display and keyboard (22/12/2026):** the colour display (`VIDEO` 2) on a Pmod VGA and the PS/2 keyboard on a
  Pmod PS/2, both on header J1 (`../../doc/wiring-ulx3s.md`); on the board, both signals on two monitors, and the
  CLI typed at from the keyboard.

## Results (17/12/2026)

- At 50 and at 60 MHz: 77 of the test programs through the loader pass, none fail; 15 are skipped (the
  card, the keyboard, no expected output) and `int2test` needs the simulation's GPIO loop. BASIC's test
  session passes with the card connected.
- The CLI boots from the card and runs BASIC: ClockSP5 (our compiler's BASIC) 94.2 at 50 MHz and 112.1
  at 60 MHz (19% for 20% more clock), against 158.2 on the Tang Nano at 81 MHz (measured 6-7/12/2026, with
  an older BASIC: 138.2 on 19/12/2026, below).
- In simulation: `SDRAM=1 SDW=16 CAP_NEG=1 MHZ=50 ./sysall.sh` passes 59 of 59.
- The slowest path now is the choice of the next fetch address (a cache's wait, a redirect, an early jump's
  target) into the instruction cache. An extra fetch stage between the instruction port and decode was
  tried and made it slower (a median of 57.6 MHz): that loop needs a redesign of the fetch, kept for a
  successor to OPC7.

## Results (18/12/2026)

The caches' waits no longer steer the fetch address: it is chosen as if both waits were low, and the
waits only decide which registers change (`opc7hpcpu.v`). The write buffer's push is registered, and
it holds 8 words here. The tags moved to block RAM.

- Fmax at 60 MHz, 16 seeds, median and best: 62.4 and 64.5 MHz with distributed RAM tags, 61.0 and 64.7
  with block RAM tags; with the SD card, block RAM tags 59.4 and 61.1 (5 seeds meet 60), and distributed
  RAM tags fail on all 32 seeds tried (57.4 the best).
- Cycles: the geometric mean over the 59 programs in simulation is 0.6% above the 17/12 design (writef
  the most, 1.4%); the 4-word buffer alone would be 1.5%.
- On the board, block RAM tags with the SD card: 77 programs pass, none fail, 15 skipped; BASIC's test
  session passes; ClockSP5 114.2. In simulation 59 of 59 with `WB=8` and with the defaults.
- The slowest paths now start at a tag block RAM (5.8 ns clock to output) and end at EA's registers
  (their enables), through the hit and the wait; routing is about half the delay, and the seeds differ
  only in it.

## Placement (19/12/2026)

Across the 16 seeds the logic on the slowest path was the same (8.2-8.7 ns) and only the routing differed
(7.8-10.0 ns): the slow seeds put a tag block RAM in row 70, or spread the CPU's register enables over
30 columns. With `region.py`, at 60 MHz with the SD card, 16 seeds:

| placement | median | best | seeds meeting 60 MHz |
|---|---|---|---|
| unconstrained | 59.4 | 61.1 | 5 |
| ROMs and frame buffers to the left only | 60.5 | 63.9 | 10 |
| both (`region.py`) | 61.3 | 63.2 | 14 |
| `keep_hierarchy` on the CPU, caches and memory system, unconstrained | 56.0 | 59.2 | 0 |
| the same, with the box | 58.5 | 61.8 | 2 |

`keep_hierarchy` gives every cell its module's name, but costs 19% more LUTs (5427 against 4577) by
stopping yosys optimising across the modules. Pinning all the block RAMs where the best seed put them, and
leaving the logic free, was worse (a median of 56.9). A narrower box (columns 92 to 122) did as well as
the first default (84 to 122); with the 8K caches the box starts at column 76, for their block RAMs.

## Caches (19/12/2026)

The caches are 8K words each (`IC_AW`, `DC_AW` 13 in `ulx3s_sys.v`; 4K on the Tang Nano, whose block RAMs
are nearly all used). In simulation (`ICAW`, `DCAW` for `sysrun.sh`), against 4K and 4K, cycles over the 59
programs (geometric mean):

| caches | cycles |
|---|---|
| 8K instructions, 4K data | 0.0% |
| 4K instructions, 8K data | -3.5% (kperms -19%) |
| 4K instructions, 4K data in 2 ways | -3.6% |
| 8K and 8K | -3.5% |
| 16K and 16K | -3.4% |

The data cache's gain is from conflicts (two ways of 4K do as well as 8K), not its size; these programs
are small. BASIC gains from both. ClockSP5 at 60 MHz:

| caches | CG BASIC | SIAL BASIC |
|---|---|---|
| 4K and 4K | 114.2 | |
| 4K instructions, 8K data | 119.0 | |
| 8K and 8K | 122.1 | 70.6 |
| the Tang Nano at 81 MHz, 4K and 4K (19/12/2026) | 138.2 | 83.8 |

The Tang Nano is 13% faster with CG BASIC for 35% more clock. The 8K caches need 60 block RAMs (of 208) and,
with `region.py`'s box from column 76, place as well as 4K: 16 seeds with the SD card, a median of 62.5 MHz,
the best 65.4, 15 meeting 60. That took one change: the write buffer's staging register (`opc7_memsys.v`'s
`p_e`) loads at every edge, as it is read only in the cycle after a push; while `w_push` enabled it, the
8K build's slowest paths ended at its 53 enables (a median of 60.1). On the board: 77 programs pass, none fail.


### The multiply/divide unit (20/12/2026)

The multiply/divide unit (`opc7_mdc.v`, four MULT18X18D of 156) costs the ECP5 no clock: 16 seeds with the
SD card, a median of 64.3 MHz against 62.5. With mulstep and divstep out of OPC7, the EA and MEM register
fields no longer zeroed into the flip-flops (see the Tang Nano's README), and the LUT mapping for delay
(`../abc9_delay_ecp5.scr`, now the default), 16 seeds:

| build | median | worst | best | meeting 60 | LUTs (TRELLIS_COMB) |
|---|---|---|---|---|---|
| unit, mulstep/divstep out | 62.6 | 59.3 | 65.2 | 15 | 5991 |
| + the EA and MEM fields | 64.9 | 62.4 | 67.8 | 16 | 6303 |
| + delay mapping (default) | 66.4 | 62.0 | 69.3 | 16 | 8120 |

On the board: 78 programs pass, `int2test` fails (the GPIO loop), 15 skipped; BASIC's test session passes.
The SD card's programs built before 20/12/2026 use mulstep and divstep and must be rebuilt.
