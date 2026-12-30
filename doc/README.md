# OPC7 FPGA system

*opc7system · 10 December 2026*

A complete computer around the pipelined opc7hpcpu, built for the Tang Nano 20K and the ULX3S (an ECP5 board). It has 1M words of main memory in SDRAM, behind instruction and data caches. Its boot ROM holds a serial loader and firmware behind a CPC-style jump block. The system has a VGA display, a PS/2 keyboard and a microSD card with a FAT filesystem. At reset it boots a CLI from the card, which runs BCPL programs and a BBC-style BASIC.

Documents:

- [manual.md](manual.md): the OPC7HP manual, the instruction set (a page for each instruction)
- [firmware.md](firmware.md): the firmware guide, every jump block call
- [basic-reference.md](basic-reference.md): the OPC7 BASIC reference guide, every keyword
- [basic.md](basic.md): OPC7 BASIC's design, how it works, and its tests
- [storage.md](storage.md): the SD card, FAT, boot and CLI
- [wiring.md](wiring.md): wiring the VGA and PS/2 on the Tang Nano 20K; [wiring-ulx3s.md](wiring-ulx3s.md): on the ULX3S
- [opc-next.md](opc-next.md): design notes for a successor to OPC7 (ideas only)
- [jumpblock.md](jumpblock.md): the jump block's design
- [colour.md](colour.md): colour modes for the ULX3S, the design
- [benchmarks.md](benchmarks.md)

| **81 MHz** | **7479** | **1M words** | **115200** |
|---|---|---|---|
| CPU clock (PLL from 27 MHz), the SDRAM at half that, 40.5 MHz; 94.1 MHz estimated Fmax | logic cells on the Tang Nano 20K (6443 LUT4 + 1036 ALU), 2511 flip-flops | main memory in SDRAM, behind 4K-word instruction (2-way) and data caches; 44 of 46 block RAMs | baud UART, 64-entry FIFOs each way |

## Block diagram

![The OPC7 FPGA system: opc7hpcpu; its memory bus (vda) to the boot ROM, the caches and the RAM; its I/O bus (vio) to the UART, GPIO, the CPC link (planned), cache control, interrupts and timers, the display, the PS/2 keyboard and the SD card](img/block-diagram.svg)

The dashed box is planned, not built. The drawing is made by `gen_diagram.py`.

## I/O registers

| Port | Register | Read | Write |
|---|---|---|---|
| `0x00` | UART status | bit 0: room in the TX FIFO; bit 1: data in the RX FIFO | empty both FIFOs |
| `0x01` | UART data | pop a byte from the RX FIFO | push a byte into the TX FIFO |
| `0x10` | GPIO input | pin levels (synchronised); on the ULX3S bits 28, 29 the calendar clock's I2C SCL and SDA | ignored |
| `0x11` | GPIO output | output register | output register |
| `0x12` | GPIO direction | direction register | 1 drives the pin |
| `0x20-0x21` | CPC-CPLINK | reads 0 (not yet built) | ignored |
| `0x30` | Cache control | bit 0: instruction cache present; bit 1: data cache present | bit 0, bit 1: invalidate it |
| `0x31` | Reset status | bit 0: the last reset was a break on the UART (not power-on or S1) | - |
| `0x32` | Write protection | bit 0: WP, data stores to 0x0000-0x1FFF ignored; bit 1: one was | bit 0: WP; bit 1: clear the flag |
| `0x33` | Second interrupt line | bit 0: enabled; bit 1: wanted (its input low) | bit 0: enable |
| `0x50` | Interrupts pending | bit 0 UART RX data, 1 timer 1, 2 timer 2, 3 UART TX room, 4 PS/2 byte waiting (masked or not) | 1s clear the timer events |
| `0x51` | Interrupt mask | as written (reset 0; the loader sets bit 1) | 1: the source may interrupt |
| `0x52` | Interrupt source | the lowest numbered pending, unmasked source, or 0xFFFFFFFF | - |
| `0x60, 0x61` | Cycles, clock | cycles since reset; the clock in kHz | - |
| `0x64-0x66, 0x68-0x6A` | Timers 1 and 2 | period, count, control | period (restarts the count); control bit 0 run, bit 1 one-shot |
| `0x70` | PS/2 status | bit 0: a byte waiting; bit 1: a bad frame; bit 2: a byte lost | - |
| `0x71` | PS/2 data | pop a byte | - |
| `0x80` | SPI data (SD card) | the byte last received | a byte to send: starts an 8-bit transfer, which receives one too |
| `0x81` | SPI control | bit 0: busy | bit 1: chip select; bits 15-8: the clock divider |
| `0x90` | Multiply/divide unit: A | A | A, an operand |
| `0x91, 0x92` | Multiply/divide unit: multiply | - | B: starts {HI, LO} := A * B, unsigned (0x91) or signed (0x92); 2 cycles |
| `0x93, 0x94` | Multiply/divide unit: 64-bit divide | - | D: starts {HI, LO} / D, unsigned (0x93) or signed (0x94) |
| `0x95, 0x96` | Multiply/divide unit: 32-bit divide | - | D: starts A / D, unsigned (0x95) or signed (0x96) |
| `0x98, 0x99` | Multiply/divide unit: LO, HI | the product's low and high words, or the quotient and the remainder; the read waits (dwait) while the unit is busy | LO, HI |
| `0x9A` | Multiply/divide unit: leading zeros | the number of leading zeros in A (32 if A is 0) | - |
| `0x9F` | Multiply/divide unit: status | 0x4D44 in bits 31-16; bit 1: the last divide overflowed or divided by 0; bit 0: busy | - |
| `0x40` | Display control (VIDEO) | as written; bit 31: vertical blanking | bit 0: on; bit 1: cursor shown; bits 6-4, 10-8, 14-12: foreground, background, border (R, G, B) |
| `0x41` | Cursor (VIDEO) | as written | column + 256 * row (13 bits): the text position, and the 8 x 8 cell the cursor blinks in |
| `0x1000-0x1FFF` | Frame, words (VIDEO) | 16 words a line, the leftmost pixel in bit 31 | the word |
| `0x4000-0x7FFF` | Frame, bytes (VIDEO) | 64 bytes a line, the leftmost pixel in bit 7 | the byte |

Other I/O addresses read as 0 and ignore writes.

## Phases

| Phase | Contents | Status |
|---|---|---|
| 1 | CPU, dual-port boot ROM, block RAM main memory, UART, GPIO, I/O decoding. Simulation, then Tang Nano 20K. | done 13 Nov |
| 2 | UART boot loader in ROM, host loader and test runner. | done 22 Nov |
| 3 | Main memory in SDRAM on the Tang Nano 20K, without caches: controller, bring-up test, checking model. | done 22 Nov |
| 4 | Instruction and data caches with SDRAM burst fills, tested by a random-traffic testbench, all programs in simulation and on the board. At 72 MHz. | done 23 Nov |
| 4a | 81 MHz: the boot ROM behind the caches, and nextpnr's port B address timing fixed. All programs pass at 81 MHz on the board and in simulation; the default stayed 72 for margin. | done 23 Nov |
| 4b | A 4K-word instruction cache (half the block RAMs to drive from the fetch address): 81 MHz with margin, now the default; all 68 programs on the board and 58 in simulation pass. | done 25 Nov |
| 4c | Beyond 81 MHz: the CPU takes a miss a cycle later (a registered freeze), and jumps to an ALU result a cycle later. Timing mock-ups (6 Dec) gave too little on the Tang Nano to be worth it there, so this waits for the ECP5 boards. | parked |
| 4d | A 2-way set associative instruction cache (same 4K words, two ways of 2K), and the boot ROM doubled to 8K words, with programs now starting at 0x2000. | done 5 Dec |
| 4e | An open-page SDRAM controller with back-to-back writes from the write buffer: about 28% of all cycles had been stores waiting for it. ClockSP5 141.6 to 170.1 (with an 8-word buffer; 4 words kept for Fmax). | done 6 Dec |
| 5 | The ULX3S ([its README](../synthesis/ulx3s/README.md)): its SDRAM, 16 bits wide, two transfers a word; 60 MHz, 8K-word caches, an 8-word write buffer; the CLI and BASIC from its SD card. Its colour display on a Pmod VGA and its PS/2 keyboard on a Pmod PS/2 ([wiring-ulx3s.md](wiring-ulx3s.md)), on the board 22 Dec; the CLI and its file manager at 80 x 50 there. | done 17-22 Dec |
| 5a | Display: 512 x 256 monochrome, VGA through a Pmod, in I/O space. Hardware, text routines, font, BCPL streams, a blinking cursor and the loader on the screen, all on the board. | done 25 Nov |
| 5b | The system's own interface, free of the BBC MOS layout (PiTubeDirect's): one jump table for every ROM call (UART, screen, I/O, later the keyboard), like the Amstrad CPC's firmware jump block, in one header (design: [jumpblock.md](jumpblock.md)); and the syslib split: the OPC library's opc7_syslib.s common, each platform's calls in a file of its own (opc7_plat_tube.s for PiTubeDirect, system/opc7sys_plat.s here, on the tick: sys_cputime and sys_delay now work; the tests whose output shows the platform or a time are checked against system/expected/). The split done 27 Nov; the jump block 28 Nov: 40 calls in 7 packs, the keyboard's pack to come (simulation; the board next). | done 28 Nov |
| 5c | Interrupts: a controller for four sources (UART RX data, two timers, UART TX room) on the CPU's int_b[0], a cycle counter and two timers, and the ROM's 1 kHz tick (sys_ticks, milliseconds) with its handler. The UART's FIFOs at 64 entries. | done 26 Nov |
| 6a | PS/2 keyboard: a receiver (opc7_ps2.v, I/O 0x70, interrupt source 4, pins 30 and 31) and the ROM's decoder of scan code set 2 into a key buffer, read by the jump block's KM calls and by CON READ CHAR (UK layout, mkkeys.py). On the board with a UK keyboard: every key right. | done 30 Nov |
| 6b | The system's own BCPL compiler (compiler/, CG=1), straight to OPC7 code: about 37% fewer cycles than the SIAL route. Both routes stay in the tests. | done 2 Dec |
| 6c | SD card ([storage.md](storage.md)): an SPI master; the SD pack in the jump block; FAT16 and FAT32 in BCPL (fat.b) with long names, behind the streams as SD: files; reading, writing and updating files. | done 3-7 Dec |
| 6d | Boot from the card: a program file format, and CLI.BIN loaded at reset (the serial loader as the fallback). The CLI (cli.b) runs programs from the card and stays resident. The heap (heap.b): getvec and freevec that give memory back. | done 4 Dec |
| 6e | Graphics in the ROM: lines, fills, a pen with BBC GCOL actions, screen modes. | done 5 Dec |
| 6f | OPC7 BASIC ([basic.md](basic.md)): a BBC BASIC-like interpreter in BCPL. Integers and reals, strings, procedures and functions, graphics, files (OPENIN, OPENOUT, OPENUP), the ? and ! operators, CALL and USR, an inline assembler, and WHILE, CASE and multi-line IF from BASIC V. ClockSP5 about 158 on the board. | done 5-7 Dec |
| 6g | Documentation: the firmware guide ([firmware.md](firmware.md)), the instruction set manual brought up to date, this page, and the wiring guide ([wiring.md](wiring.md)). | done 7 Dec |
| 6h | The CLI's **fm**, a two-panel file manager in the style of Norton Commander, every key with a Ctrl equivalent for the parallel keyboard to come; and **recv**, files sent over the UART by `sendfile.py` (blocks with CRC-32, about 7 KB/s), so programs reach the card without swapping it. Cache miss measurements, and hashed cache sets as an experiment (off). | done 8 Dec |
| 6i | BASIC: `CALL` and `USR` pass `A%` to `G%` in r1 to r7 (as BBC BASIC for ARM) and take word addresses, as `P%` and labels do; a BBC program's call of the MOS (`CALL &FFF1`) is an error naming it. `INPUT` takes `TAB(x, y)`, `SPC` and `'`; Esc at `GET` and `INKEY` is an Escape error; `VDU 23,1` hides the cursor; a `PROC` or `FN` call finds its `DEF` once (27% fewer instructions a call). enigma, pi-spigot and terrain run on the board. | done 8-9 Dec |
| 6j | Firmware: TXT OUTPUT keeps every register, as the CPC's does, over a new TXT OUTPUT RAW that BCPL's screen stream uses at its old speed; CON WRCH to the screen 10% faster. | done 9 Dec |
| 6k | The documents in Markdown for GitHub: the manual ([manual.md](manual.md), from `gen_manual.py`) and this page, their drawings as SVG files. | done 10 Dec |
| 6l | Two ROMs: the boot ROM holds code only, read only by instruction fetches (single-ported), and its tables (the font, the keyboard's, the strings, the jump block's defaults) are in a 1K-word table ROM in I/O space at 0x2000, copied to RAM from 0 at reset and at each `g`, so a program can change the font. The data port never reads the boot ROM. On the Tang Nano, 16 seeds: clk median 78.5 to 80.3 MHz, seeds meeting 81 MHz 2 to 6, the best 82.4 to 86.0; LUT4 4495 to 4542, BSRAM 42 to 44 of 46. | done 14 Dec |
| 6m | Write protection of the tables' RAM (0x0000-0x1FFF, I/O 0x32): stores there ignored while WP is set, as the ROM sets it after each copy, with a sticky flag; checked from registers (the write buffer keeps WP with each store, masked at the SDRAM by DQM). Tang Nano, 16 seeds: 6 LUT4, 11 DFF and 1 RAM16 more; Fmax unchanged within the seeds' spread (median 82.6 MHz). | done 14 Dec |
| 6n | A multiply/divide unit in I/O space (0x90), in place of the CPU's mulstep and divstep, on both boards; the compilers' library uses it, and BASIC's reals and SQR. | done 20-21 Dec |
| 6o | BASIC placed for the caches: its stack and statics kept apart, and its busiest routines in an order found by a search (`system/order/search.py`). ClockSP5 220 on the Tang Nano, 182 on the ULX3S. Searched again after the colour display had moved routines: 218 and 183 (22 Dec). | done 21 Dec |
| 6 | The parallel ASCII keyboard (Maxi Switch Max II: waiting for its connector), other cache designs. | later |
| 7 | The CPC-CPLINK interface (a link to an Amstrad CPC as terminal). | last |

## Status

### Built

- `opc7hsys.v`: the board-independent system, with ROM, RAM (block RAM or SDRAM, sharing it between the CPU's two ports), I/O decoding, GPIO and the break reset.
- `sdram_ctrl.v`: the SDRAM controller (one word an access, closed page, refresh; at the CPU's clock or half of it, its timing worked out from the clock), and `sdram_model.v`, a model of the part for simulation that checks the command timing.
- `opc7_mdc.v`: the multiply/divide unit (20/12/2026, MDC=1 by default; `mdc_tb.v` checks it against random operands): a 2-cycle multiply on four 18 x 18 DSP multipliers, and a divider that runs in the background, 6 cycles plus the quotient's bits rounded up to a byte (15 on average, at most 38). Signed divides truncate towards zero, the remainder taking the dividend's sign; dividing by 0 gives quotient 0, remainder the dividend, and the flag. The library's multiply and divide (`firmware/opc7sys_muldiv.s`) use it, and so does BASIC's real arithmetic (`firmware/opc7sys_real.s`, 21/12/2026); OPC7's mulstep and divstep were taken out for it (with them, the Tang Nano missed 81 MHz).
- `opc7_uart.v`: UART with FIFOs and a clock divider. `opc7_ps2.v`: the PS/2 keyboard's receiver, with `ps2_tb.v`. `opc7_spi.v`: the SD card's SPI master. `opc7_int.v`: the interrupt controller and timers.
- `opc7_video.v`: the display, the frame RAM, VGA timing and I/O registers; `video_tb.v` rebuilds its picture from the sync edges and checks every pixel.
- `tn20k_sys.v`: the Tang Nano top, with PLL, power-on reset, S1 reset and LEDs (LED 5 shows halted).
- `opc7sys_rom.s`, `opc7sys_screen.s`: the firmware behind the jump block ([jumpblock.md](jumpblock.md)), a CPC-like set of calls in packs (kernel and tick, text, graphics, display, UART, console, I/O) at fixed slots from 0x0800, each through a vector in RAM; `mkjump.py` makes the slots and their addresses for assembler and BCPL from one table. `opc7sys_defs.s`: the I/O ports and system space. `opc7sys_plat.s`: the syslib's platform part, on the console calls.
- `opc7sys_loader.s`: the boot loader. Hex records with checksums, and commands to run, read, zero and sum memory. Every character is echoed, so it works from a terminal too. With the display, its output goes to the screen as well.
- `opc7sys_font.s`: the unscii-8 characters (public domain). `opc7sys_km.s`, `opc7sys_keys.s`: the keyboard's decoder and key tables. `opc7sys_sd.s`: the SD card's commands. `opc7sys_boot.s`: the boot from the card.
- `streams.b`, `devices.b`: standard BCPL streams over the UART, the screen and the card's files, through the jump block. `fat.b`: the FAT filesystem. `heap.b`: the heap. `cli.b`: the CLI, with `fm.h` (the file manager) and `recv`. `basic.b`: OPC7 BASIC. `edit.h`: the line editor both use (cursor keys, history; BASIC's `EDIT n`).
- `compiler/`: the system's own BCPL compiler, built with CG=1.
- `sysload.py`: sends a program to the board (zero the RAM, records, check the sum, run) and shows or checks its output. `sysboard.sh` runs a list of programs that way.
- `sysrun.sh`, `sysall.sh`: build programs for the system and simulate them, through the loader (`LOAD=1`: loaded through its records). Since 28 Nov the simulator is Verilator, about 50 times faster than Icarus (`SIM=icarus`), which runs a program to the same cycle: the whole suite in minutes.
- `build_sys.sh`: the Tang Nano bitstream, the loader alone or with a program in RAM.
- `sendfile.py`: sends a file to the CLI's `recv`, over the UART. `mkcard.sh`: the card's contents (the CLI, the programs, BASIC and its demos and benchmarks).
- `doc/gen_manual.py`, `doc/gen_diagram.py`: the manual and this page's block diagram, Markdown and SVG.

### Checked

- **On the board, block RAM:** hello and echo (13 Nov); then through the loader, 37 of 48 programs. The other 11 need more heap or stack than 16K words leaves with the BCPL start-up's layout.
- **On the board, SDRAM:** the bring-up test, 2M words written and read back in every pass with no error; then at 54 MHz 28 programs through the loader, all passing, among them eval, ex7, enig, enigma-m3, heapsort and heapqsort, which 16K words was too small for. At 81 MHz with the SDRAM at 40.5 (23 Nov): the bring-up test with no error, and 30 programs, all passing.
- **On the board, caches:** all 63 programs through the loader pass at 72 MHz and, with the ROM behind the caches, at 81 MHz (23 Nov), the big sorts among them. At 72 MHz: Against the block RAM system at 54 MHz: median 1.12× on the 35 programs that run over 5 ms, up to 1.32× (the clock ratio) for programs that stay in the caches, 0.8× for the worst (sudoku, ack).
- **On the board, display:** frametest, streamtest (streams, text, scrolling, pixels), and the test pattern and a BCPL demo, complete and steady, on a 1024 x 768 LCD (24 Nov); with the loader's screen and cursor, 8 programs through the loader, all passing (25 Nov).
- **Interrupts (26 Nov):** inttest (the tick against the cycle counter, a one-shot timer, an unhandled source masked off) on the board at 81 MHz, and all 69 programs through the loader with the tick running; in simulation all 58 programs and the 7 display programs with a tick every 500 cycles.
- **Keyboard (30 Nov):** kbtest on the board with a UK keyboard: every key, Shift, Caps Lock, Ctrl, the arrows, the F keys, Delete and Esc.
- **SD card (3-7 Dec):** blocks read and written on the board; FAT16 and FAT32 images, SDSC and SDHC cards, in simulation with a card model; the boot from the card, the CLI, and BASIC's files (OPENUP's results matching Brandy) on the board.
- **6-7 Dec:** 77 programs through the loader on the board with both compilers; in simulation the suite 59/59 on both routes, with SDRAM and with block RAM. ClockSP5 in BASIC: 158.2 on the board.
- **Latest (8-9 Dec):** on the board, fm and `sendfile.py`/`recv` (about 7 KB/s), BASIC's examples (enigma, pi-spigot, terrain) and the bitstream of 9 December with TXT OUTPUT RAW, all working; in simulation the suite 59/59, and the CLI, BASIC, display and keyboard tests on both routes.
- **In simulation:** all 58 claude-tests and bcpltests programs pass through the loader (sysall.sh), and echo with its input; a load through records, each loader command, and a break during a run, followed by a correct second run. With the SDRAM model: hello, fact, writefmt, cmptest, echo, a load through records and a break, with no timing errors; hello, fact, cmptest and echo also at 108 and 81 MHz with the SDRAM at half the clock.

## Tang Nano 20K build

|  | System | CPU alone |
|---|---:|---:|
| Logic cells (LUT4 + ALU) | 5267 | 1397 |
| Flip-flops | 1964 | 418 |
| RAM16 (register file, UART FIFOs, write buffer) | 66 | 16 |
| Block RAM | 42 of 46 | 8 |
| PLL | 2 of 2 | 0 |
| Fmax estimate | 83.6 MHz | 96.8 MHz |

The system: the loader bitstream of 9 December at 81 MHz (today's is above), with the caches, the display (its pixel clock on the second PLL, 195 MHz estimated against 64.8 needed), the keyboard and the SD card; the fastest of 16 nextpnr seeds. The CPU alone: opc7hpcpu with mulstep, divstep, bext and bdep, -nowidelut, the 5-seed median from 5 December in its test top (4K-word RAM). Cells are counted as in results.txt.

## Notes

- **Program layout.** Programs start at 0x2000, above the 8K-word ROM, and reach the firmware only through the jump block, so the ROM can change without rebuilding them. Program files on the card can be loaded at any address.
- **One ROM for every program.** The boot ROM is the loader, the boot and the firmware, as code only: its tables (the font, the keyboard's, the strings) are in a small table ROM in I/O space, copied to RAM from 0 at reset, so a program can change the font. A program's image only gives the RAM, so one bitstream runs anything, and a program can still be built into a bitstream's RAM and started with `g`.
- **Wiring.** The display and the keyboard are the only things to wire: see [wiring.md](wiring.md) (the ULX3S: [wiring-ulx3s.md](wiring-ulx3s.md)). The card, the UART (through the USB-C port) and reset (S1) are on the board.
- **Breaks through the Tang Nano's USB bridge.** The bridge (a BL616) doesn't pass on a real break, so sysload.py sends a zero byte at 9600 baud, which holds the line low for 0.94 ms, over 100 bit times at 115200.
- **Memory layout.** The BCPL start-up code puts the heap at 0xFEFFF and the stack frames 4K words above the global vector, for a large memory: with the SDRAM's 1M words every program gets the layout it has in the emulator. With 16K words of block RAM, repeated through the space, they can collide. The CLI is the exception: it sits at 0x2000 with its own heap below 0x20000, and the programs it runs from the card are loaded from 0x20000 up, so it stays resident.
- **SDRAM clock.** The SDRAM clock is the system clock inverted, from an ODDR in the pin's I/O cell. Through general routing (nextpnr can't reach the pin with dedicated clock routing) its delay moved the read data a cycle later than expected; with the ODDR the data is valid from 37-49 ns after a READ, measured at 54 and 40.5 MHz. The capture point is set per SDRAM clock: 3 cycles at 54 MHz, 2.5 at 40.5.
- **Clock speed.** 108 MHz with the SDRAM at 54 was the aim, and the SDRAM side works there, but the system routes at about 85 MHz: the CPU's paths. yosys and nextpnr don't work harder for a harder target, so 81 MHz was the target. With the caches a build at 81 MHz first failed on the chip: nextpnr before 19 Nov (538fd34c) did not time the port B address of a dual-port block RAM, so the caches' addresses were unchecked. Placed with the path timed, and the ROM behind the caches, 81 MHz passes everything (82.2 MHz estimated). Fmax figures from before that fix are too high for any design that reads a block RAM on port B. The limiting path is the data cache's wait to the instruction cache's address; more speed needs the CPU to take a miss a cycle later.
- **Read window with bursts.** A single read leaves its word on the bus, so late captures looked right; in a burst the next word follows. Measured with alternating words: the data is valid from about 1.5 cycles + 10 ns to 2.5 cycles + 6.5 ns after a READ; captured at 2.5 cycles at 36 and 40.5 MHz.
- **Distributed RAM tags.** The data cache's tags in LUT RAM failed on the board at first, from the same untimed paths; timed properly they work but are no faster, so block RAM tags are used.
- **Halt.** opc7hpcpu gained a `hlt` output so the system can stop the CPU at the end of a program. Without it, a finished program would return to address 0 and start again.
- **Checked on the board.** The UART pins (69 TX, 70 RX), S1 (pin 88) and the halt LED work as constrained.
