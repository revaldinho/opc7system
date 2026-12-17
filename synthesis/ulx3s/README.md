# The OPC7 system on the ULX3S

The ULX3S (v3.0.8: Lattice ECP5 LFE5U-85F-6, a W9825G6KH-6 SDRAM, 16 bits wide and 32 MB, an FTDI USB serial
port, a microSD slot), first brought up on 17/12/2026.

## Files

| | |
|---|---|
| `ulx3s_sys.v` | the board's top: the system (`../../system/hardware/opc7hsys.v`) with its clocks, reset, LEDs and buttons |
| `ulx3s_pll.v` | a clock from the 25 MHz oscillator |
| `ulx3s_sys.lpf`, `ulx3s_sdram.lpf` | the pins (from emard's `ulx3s_v20.lpf`) |
| `build_sys.sh` | builds the system's bitstream (below) |
| `load.sh` | loads a bitstream into the FPGA's SRAM and waits for the serial port to come back |
| `boardtest/` | the first test: clock, PLL, the serial port, LEDs and buttons |
| `sdram_test/` | the SDRAM bring-up test (`../tangnano20k/sdram_test/sdram_test_core.v`) on this board |
| `ulx3s.lpf` | the CPU-only builds' pins (`../Makefile`, BOARD=ulx3s) |

Loading into SRAM leaves the flash (the factory design) alone, and the board goes back to it at power off.

## The system

    ./build_sys.sh loader                   # the boot loader in ROM, main memory in the SDRAM
    MHZ=60 SD=1 ./build_sys.sh loader       # at 60 MHz, the SD card connected
    ./load.sh build/loader.60m.sd/ulx3s_sys.bit

Then, from `../../system`, with `PORT=$(ls /dev/serial/by-id/*ULX3S*)` (the ttyUSB numbers move):
`sysload.py prog.hex --port $PORT`, or `sysboard.sh` for the test programs. The port disappears for a
second or two after each load.

- **Clock:** 50 MHz by default; 60 MHz (`MHZ=60`) passes everything. The CPU, caches and SDRAM share one clock.
- **Main memory:** the low 1M words of the SDRAM, behind the same caches as the Tang Nano's (a 2-way 4K word
  instruction cache, a 4K word data cache, a 4 word write buffer). The SDRAM runs at the CPU's clock; a word
  is two 16-bit transfers (`sdram_ctrl.v`, `DQW` 16), and read data is captured 2.5 cycles after a READ, on
  the clock's falling edge (`CAP_NEG`). `sdram_test` measured the window at 60 MHz: valid from about 34 to
  49 ns after the READ, the capture at 41.7. The refresh is 8192 rows in 64 ms.
- **The caches' tags** are in distributed RAM (`IC_TAGL`, `DC_TAGL`): from block RAM (5.8 ns clock to
  output) they were the critical path, a median of 55 MHz over 16 seeds against 63.
- **The SD card** is connected only with `SD=1`: at power-on the ROM then boots `CLI.BIN` from it.
- **BRAM=1:** main memory in 64K words of block RAM instead (`sysload.py --ram-aw 16`).
- **Not yet:** the display's pins (it is in the build, with its 65 MHz pixel clock, so programs that read
  the frame pass) and PS/2. They wait for headers.

## Results (17/12/2026)

- At 50 and at 60 MHz: 77 of the test programs through the loader pass, none fail; 15 are skipped (the
  card, the keyboard, no expected output) and `int2test` needs the simulation's GPIO loop. BASIC's test
  session passes with the card connected.
- The CLI boots from the card and runs BASIC: ClockSP5 (our compiler's BASIC) 94.2 at 50 MHz and 112.1
  at 60 MHz (19% for 20% more clock), against 158.2 on the Tang Nano at 81 MHz.
- In simulation: `SDRAM=1 SDW=16 CAP_NEG=1 MHZ=50 ./sysall.sh` passes 59 of 59.
- The slowest path now is the choice of the next fetch address (a cache's wait, a redirect, an early jump's
  target) into the instruction cache. An extra fetch stage between the instruction port and decode was
  tried and made it slower (a median of 57.6 MHz): that loop needs a redesign of the fetch, kept for a
  successor to OPC7.
