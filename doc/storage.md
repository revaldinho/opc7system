# Storage: an SD card with a FAT filesystem (design, 03/12/2026)

The Tang Nano 20K has a TF (microSD) slot wired to the FPGA. The plan: the card in SPI mode, a
small SPI master, the card's commands in the boot ROM, a FAT filesystem in BCPL behind the
streams, and a CLI on the card that the ROM starts at reset. Nothing here is built yet.

Decided (03/12/2026): SPI mode; read-only first (writing files later); the CLI a BCPL program on
the card, the serial loader kept as the fallback; the CLI stays resident while it runs an
application, and resumes after it.

## 1. Hardware: an SPI master

SPI mode uses four of the card's pins: clock, CMD as MOSI, DAT0 as MISO and DAT3 as chip select.
The native 4-bit mode would be up to 25 MB/s but needs CRC7 and CRC16 and a command and data state
machine in hardware; SPI mode is a byte shifter, enough for loading programs and BCPL file
streams.

`system/hardware/opc7_spi.v`, a new device (I/O 0x80, polled, no interrupt):

| Port | Read | Write |
|---|---|---|
| 0x80 data | the byte last received | a byte to send: starts an 8-bit transfer, which receives one too |
| 0x81 status/control | bit 0 busy | bit 0 chip select (1 asserted), bits 15-8 the clock divider |

- The clock: the system clock divided, about 400 kHz while the card starts up, then up to about
  20 MHz (81 MHz / 4).
- Speed: a byte takes 8 SPI clocks, about 0.4 us at 20 MHz, and the CPU's loop about as much again:
  roughly 1 MB/s, a 20 KB program in a few tens of milliseconds.
- Later, if wanted: a 32-bit data register (4 bytes a transfer), or a 512-byte sector buffer in one
  block RAM filled by the hardware.
- Pins: clock, MOSI, MISO and chip select from Sipeed's Tang Nano 20K schematic (to be checked
  there, with whether a card-detect switch is wired and the slot's pull-ups), in `tn20k_sys.cst`.

Testing: an SD card model in `system/hardware/sys_tb.v`, answering the SPI-mode commands used
(CMD0, CMD8, CMD55 and ACMD41, CMD58, CMD17 read, later CMD24 write) from a disk image file. The
image is a real FAT filesystem made on the host (`mkfs.fat`, `mtools`), so the whole stack, driver,
FAT and streams, runs in simulation with Verilator before a card is used; then a real card on the
board, filled on the Mac.

## 2. The card's commands: an SD pack in the jump block

In the ROM (assembler), because the boot (section 5) needs them before any program is loaded:

| Call | In | Out |
|---|---|---|
| SD INIT | | C set if a card answered; r1 its type (SDSC byte addresses, SDHC block addresses) |
| SD READ BLOCK | r1 block number, r2 address | the 512 bytes as 128 words; C set if read |
| SD WRITE BLOCK | r1 block number, r2 address | C set if written (later: section 6) |
| SD STATUS | | r1 status bits (card present, initialised, type) |

The start-up sequence (CMD0, CMD8, ACMD41 until ready, CMD58) at 400 kHz, then the fast clock;
timeouts on every wait. About 300-400 words. The ROM has about 1,600 free (0x0DC6-0x0FFF,
0x0006-0x01FF, 0x0400-0x05FF).

## 3. FAT: a BCPL module, read-only first

`software/fat.b`, a module like `streams.b` and `devices.b` (built by both routes):

- The partition table (MBR) and the boot sector (BPB): FAT16 and FAT32. Cards up to 32 GB come
  formatted FAT32; larger ones come as exFAT, which isn't supported: they would need formatting
  as FAT32.
- Following cluster chains through the FAT, with a one-sector cache of it.
- Directories: 8.3 names, subdirectories, paths. Long names shown if present (creating them later).
- open, read a byte or a block, close, a directory listing.

There is no C compiler for the OPC7, so an existing library such as FatFs can't be used: it is our
own, perhaps 600-1,000 lines of BCPL. Memory is no constraint (a sector buffer and a FAT sector
cache against 1M words).

## 4. BCPL streams

`streams.b` already finds devices by name; a file device makes standard BCPL work unchanged:

    findinput("SD:dir/file.txt")    characters, then endstreamch at the end
    findoutput("SD:out.txt")        once writing exists (section 6)

with `endread` and `endwrite` to close them.

## 5. Programs on the card, and the CLI

**A program file format.** Programs are hex records for the serial loader now. On the card, a
binary file: a short header (a magic number, the load address, the length in words, the entry
address, a checksum), then the words. `sysrun.sh` and the Makefile produce it alongside the `.hex`.

**Booting.** At reset the ROM initialises the card and looks in its root directory for the CLI
(`CLI.BIN`). Found: it loads it and runs it. No card, or no CLI: today's serial loader, so
development with `sysload.py` keeps working. Finding a file in the root directory and following
its clusters is a small piece of FAT in the ROM's assembler too (perhaps 250-300 words), separate
from the full FAT in BCPL.

**A resident CLI.** The CLI is loaded at 0x1000 as programs are now, and applications are built
for a higher address, so the CLI stays in memory while one runs and resumes when it ends:

| Words | Use |
|---|---|
| 0x00000-0x00FFF | the boot ROM |
| 0x01000-0x1FFFF | the CLI: its code and globals, its frames, its heap (getvec) and its stack |
| 0x20000-0xFFEFF | an application: its code from 0x20000, its frames, its heap from 0xFEFFF down, its stack from 0xFFEFF down (as programs have now) |
| 0xFFF00-0xFFFFF | the system space |

The CLI reads the application's file into its region (refusing one whose header gives another load
address), resets the jump block's vectors and interrupt handlers as the loader's `g` does, sets the
stack, and calls its entry; the application returns to the CLI when it ends. If it crashes, the
reset button brings the CLI back from the card.

The start-up code that `sial2opc.py` gives every program (the OPC repository; the compiler's
programs get the same) does what this needs (03/12/2026):
- It saves every register, calls `start`, restores them and returns, as for running under a
  monitor. Its stack is the caller's `r14`.
- Its end goes through the platform's `__plat_exit` (`opc7_syslib.s`) instead of a fixed `halt`.
  The Tube's (`opc7_plat_tube.s`) halts, as before. This system's (`opc7sys_plat.s`) halts unless
  `CLI_RUN` (0xFFF06, in the system space) is set, and returns if it is. The CLI sets it before it
  calls a program; `jb_init` clears it, at reset and at the loader's `g`. So the same program file
  halts when run from the loader or in simulation, and returns when run from the CLI.
- On OPC7 its addresses are loaded with `lmov`, and the compiler's jumps and calls are `lmov pc`
  and `ljsr` (switch tables are found relative to the PC), so a program can be built for any
  address: `sial2opc.py --codestart 0x20000`.
- `--heapstart` sets the heap's top (default 0xFEFFF). The CLI's must be in its own region, below
  its stack: the ROM starts the CLI with its stack at the top of the region (0x1FFFF down), and
  the CLI's heap starts below that, e.g. `--heapstart 0x1EFFF`.

For tests, `CODESTART=0x20000 ./sysrun.sh prog` builds and runs a program at that address (the
loader's `g 20000`; `sysload.py --go 20000` on the board), and an assembler program's
`# sysrun-with: prog addr` lines put such programs in its image: `software/clirun.s` runs `hello`
at 0x20000 twice as the CLI will, with `CLI_RUN` set, and checks that it comes back each time with
the registers and the stack as they were.

**The CLI itself.** A simple text CLI first: `dir`, `type`, `cd`, a program's name to run it, and
the serial loader's commands for receiving a program over the UART. Later ideas: a BASIC in its
place, as vintage computers had, or a file browser and launcher in the style of Norton Commander /
Midnight Commander on the display.

## 6. Writing files (after the CLI)

SD WRITE BLOCK (CMD24), then in `fat.b`: allocating clusters, both FAT copies, directory entries,
file sizes; `findoutput("SD:...")`. This is where a bug can damage a card's filesystem, so it is
tested on disk images in simulation first, then on a spare card.

## Order of work

1. The SPI master, its testbench and the SD card model; then reading a block from a real card.
2. The SD pack in the ROM.
3. `fat.b`, read-only, and the `SD:` streams.
4. The program file format, the start-up changes, the ROM's boot from the card and the CLI.
5. Writing files.

Each step stands on its own and can be tested on the board.
