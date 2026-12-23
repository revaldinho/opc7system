# Colour modes on the ULX3S: a design

*The design, 21/12/2026. The choices made are at the end. Built and simulated so far: the display module,
`system/hardware/opc7_video_col.v` (its head has the registers' bits), in the system with `VIDEO=2`. Not on the board yet.*

The display has one mode, 512 x 256 with one bit a pixel (`system/hardware/opc7_video.v`). The Tang Nano keeps
that: it has two block RAMs left. The ULX3S has about 150, so it can have modes with 4 and 16 colours, and text of 80
columns. Settled already:

- VGA first, as on the Tang Nano, through a Digilent Pmod VGA.
- A programmable palette.
- Mode 0 the same on both boards, and one boot ROM for both.
- 64 KB for the frame (13/12/2026), and a register for the frame's start, so that scrolling moves no memory.
- 512-wide modes on the 1024 x 768 signal, and 640-wide ones on 720 x 400 at 70 Hz: tried on both monitors, and much
  sharper than 640 x 400.

## Modes

| ROM mode | pixels | colours | text | frame | signal | a pixel on the screen |
|---|---|---|---|---|---|---|
| 0 | 512 x 256 | 2 | 64 x 32 | 16 KB | 1024 x 768 | 2 x 3 |
| 1 | 512 x 256 | 16 | 64 x 32 | 64 KB | 1024 x 768 | 2 x 3 |
| 2 | 320 x 256 | 4 | 40 x 32 | 20 KB | 1024 x 768 | 3 x 3 |
| 3 | 320 x 256 | 16 | 40 x 32 | 40 KB | 1024 x 768 | 3 x 3 |
| 4 | 160 x 256 | 16 | 20 x 32 | 20 KB | 1024 x 768 | 6 x 3 |
| 5 | 640 x 400 | 2 | 80 x 50 | 31.25 KB | 720 x 400 | 1 x 1 |
| 6 | 640 x 400 | 4 | 80 x 50 | 62.5 KB | 720 x 400 | 1 x 1 |
| 7 | 640 x 200 | 16 | 80 x 25 | 62.5 KB | 720 x 400 | 1 x 2 |

- **The BBC Micro's 320 and 160 pixel modes fit the 1024 x 768 signal exactly:** 256 lines of three make 768, and 320
  pixels of three make 960, with 32 of border at each side. The pixels of modes 2 and 3 are square.
- **Its 640 x 256 mode doesn't fit either signal.** 640 isn't a simple fraction of 1024, and 256 lines doubled are more
  than 400. Mode 5 is the nearest: 80 columns, and more than 32 rows. The alternative is 800 x 600 (640 x 512 of it),
  which a 1024 x 768 panel has to rescale and so blurs.
- A mode is a row of a small table (size, depth, signal, scale), so leaving one out saves almost nothing, and
  another is easy to add later.

BASIC's `MODE n` would keep the BBC's numbers, and take the nearest mode the board has. It asks SCR MODE INFO, so
the same program runs on both boards:

| BASIC | the BBC's | ULX3S | Tang Nano |
|---|---|---|---|
| `MODE 0`, `MODE 3` | 80 columns, 2 colours | ROM mode 5 | 0 |
| `MODE 1` | 40 columns, 4 colours | 2 | 0 |
| `MODE 2` | 20 columns, 16 colours | 4 | 0 |
| `MODE 4`, `6`, `7` | 40 columns, 2 colours (7: teletext) | 2, with two colours used | 0 |
| `MODE 5` | 20 columns, 4 colours | 4, with four colours used | 0 |
| `MODE 8` to `15` | - | ROM modes 0 to 7 as they are | 0 |

So `MODE 8` is the 64 column screen on both boards. BASIC starts in the CLI's mode: `MODE 8` on the Tang Nano, and
the CLI's 80 x 50 (ROM mode 5, `MODE 13`) on the ULX3S (22/12/2026).

## Memory

A 64 KB frame is 32 of the ECP5's block RAMs, and the system would use 84 of 208 (60 now, 8 of them the frame).

| frame | block RAMs, frame and all | what it adds |
|---|---|---|
| 32 KB | 16, 68 | no 512 x 256 with 16 colours, and 80 columns in 2 colours only |
| **64 KB** | **32, 84** | **every mode above** |
| 128 KB | 64, 116 | 640 x 400 with 16 colours; two whole screens of any mode above, for animation |

64 KB is recommended, and not only for its size. An ECP5 block RAM can be 16K x 1, so 32 of them make 16K
words with **one block RAM for each bit of the word**. Each has its own write enable, so any one pixel can be written
at any depth with no read before it, and there are no banks to choose between when the display or the CPU reads.
128 KB would bring back a choice of two banks (a little logic and delay, not timed yet).

**Decided 21/12/2026: 64 KB to start with, the size a build parameter** (`VRAM_KB`, 64 or 128). The start registers are
17 bits, enough for 128 KB in units of eight pixels at any depth, and a program asks the ROM how many screens the
mode has, so the larger frame needs no change to software.

Two screens or more already fit in 64 KB for modes 0, 2, 4 and 5 (Double buffering, below).

The frame stays in I/O space, outside the caches. It is not in the SDRAM: the display would take bandwidth from the
CPU through the 16-bit bus.

## The CPU's view

The ports of mode 0 stay as they are (0x40, 0x41, 0x1000-0x1FFF, 0x4000-0x7FFF), so programs that write the frame
themselves still run in it. All modes have one new window:

**0x8000-0xFFFF: eight pixels a port**, at any depth. The port for x, y is `0x8000 + (width / 8) * y + x / 8`, as
the byte window is in mode 0 now. The 640 x 400 modes need 32000 ports, and there are 32768. What is written there
depends on a register:

| write kind | a value written | use |
|---|---|---|
| pixels | the eight pixels themselves (8, 16 or 32 bits) | pictures, restoring what was read |
| both colours | 8 bits: a 1 is a pixel in the pen, a 0 one in the paper | text |
| pen only | 8 bits: a 1 is a pixel in the pen, a 0 is left alone | points, lines, fills, text over a picture |

A read gives the eight pixels. The hardware turns bits into pixels, so a character is eight writes, a point one, and
a span one for each eight pixels, whatever the depth: the ROM's drawing is the same code for every mode, and 16
colours are as fast as two. The pen's action (store, OR, AND, EOR, invert: BBC BASIC's GCOL) is done by the
hardware too. EOR and invert need the old pixels, so an OUT takes a cycle more with them. An IN of the display takes one cycle more than on the Tang Nano, in mode 0 too.

| port | register |
|---|---|
| 0x42 | mode |
| 0x43 | pen (bits 3-0), paper (11-8), write kind and action |
| 0x44 | display start: bits 16-0 which eight pixels are at the top left of the screen, 22-20 the pixel within them (the fine scroll, 22/12/2026); both taken at the next vertical blanking |
| 0x45 | border colour |
| 0x46 | what the display can do; 0 on the Tang Nano, as for any port not decoded |
| 0x47 | drawing start: the same for the CPU's window, taken at once |
| 0x48 | flashing: the frames each of an ink's two colours is shown |
| 0xA0-0xAF, 0xB0-0xBF | palette: two colours for each of 16 inks |

**Scrolling.** The hardware adds the display start to the display's addresses and the drawing start to the window's, and
wraps at the end of the frame memory. With the two the same, software always sees the screen from the top left, and a
scroll is a write to each and clearing the new line. In mode 0 the ROM goes on moving the frame, as on the Tang
Nano, because the old windows are not relocated.

**Double buffering.** With the two different, a program draws one screen while another is shown, then swaps them. The
display start changes only in the vertical blanking, so a swap never tears; the program waits for the blanking (SCR
WAIT FLYBACK) before drawing in the screen that was shown. A mode of up to 32 KB has room: four screens in mode 0,
three in modes 2 and 4, two in mode 5. Modes 1, 3, 6 and 7 have one. A buffered screen can't also scroll by its start,
as its new line would be the other screen's first: it has to be moved or redrawn. In mode 0 the hidden screen
is drawn through the new window, and the Tang Nano has only the one.

## Palette

Each ink is 12 bits, 0xRGB: four bits each, which is all the Pmod VGA takes, so 4096 colours. As on the CPC, **an ink
has two colours**, and the hardware changes between them every so many frames: the same twice for a steady ink. That gives
the CPC's flashing inks and the BBC's colours 8 to 15 with no software. The border has a register of its own.

SCR SET MODE loads the BBC's default colours for the depth (black and white; black, red, yellow, white; the eight
and the eight flashing). In mode 0, TXT SET COLOURS works as it does now.

## Firmware and BASIC

- The ROM had about 4100 words free. Its mode 0 code stays as it is for the Tang Nano's display; on the colour display one
  set of new routines (`system/firmware/opc7sys_colour.s`, about 1100 words) serves every mode, mode 0 too, and the old
  routines pass their calls to it. The register at 0x46 tells it which display it has. Text scrolls by moving the
  screens' starts, but in mode 0, whose four screens fill the frame, where it copies.
- The system space grew down to 0xFFE00 for the vectors (128 now) and the new variables, and the program stack starts
  at 0xFFDFF.
- New calls: one to choose the screen shown and the screen drawn, one for how many the mode has, and with the CPC's names SCR SET INK, SCR GET INK, SCR SET BORDER, SCR SET FLASHING, TXT SET PEN, TXT SET PAPER.
  GRA SET PEN, GRA PLOT and the rest keep their arguments; GRA TEST returns the ink.
- BASIC: `COLOUR` and `GCOL` with every colour of the mode, backgrounds too; `VDU 19` and `COLOUR l,r,g,b` set inks;
  `POINT` gives the ink. Its page mode and line editor already take their size from the mode. `8queens` and
  `mandset` are the programs to try.
- The cursor needs seven bits of column and six of row: its register has the room (column + 256 * row).

## Hardware

- **Clocks:** one PLL gives 65.0 MHz (1024 x 768 at 60 Hz) and 28.26 MHz (720 x 400 at 69.9 Hz; the standard is 28.322
  and 70.1). The ECP5's glitch-free clock switch (DCSC) chooses between them. yosys, nextpnr and ecppack accept both
  and the 32 block RAM frame in a trial design. On the board (22/12/2026) both signals work, and the switch between
  them, on both monitors.
- **Pins:** 14 on the ULX3S's header J1 (four each of red, green and blue, and the two syncs), 3.3 V and ground, to the
  Pmod VGA's two connectors, and PS/2's two beside them: `wiring-ulx3s.md` (22/12/2026). The silkscreen doesn't say which
  row is which. Wired with the rows the other way round, the first build gave no picture; of three builds with the pins
  moved for each other reading of the header, the one with each pair swapped did, and the leads were then swapped
  to match emard's pin file instead: the odd pins (GP) are the row along the board's edge.
- **The system's clock:** the frame isn't on the CPU's slow paths, but the new window's address (an addition) gets a
  register of its own, and a build's 16 seeds decide.
- The new display is a module of its own, `opc7_video_col.v`, chosen by a parameter (`VIDEO` 2). The Tang Nano's module is
  unchanged. Its build now synthesises a little differently, and is as fast: 82.3 to 93.1 MHz, median 89.4, all of 16
  seeds meeting 81.
- **A trial build** for the ULX3S (21/12/2026; the colour outputs folded on to an LED, for want of pins): 84 block RAMs, 11022
  logic cells (8120 before), and 60.2 to 66.3 MHz over 6 seeds, all meeting 60 (62.0 to 69.3 over 16 before). The pixel
  clock reached 78.5 MHz or more, for the 65 it needs.
- **The fine scroll** (22/12/2026): a line starts with its first eight shifted left by the fine scroll, so the load
  into the shift register became a 5-bit barrel shifter. Straight from the block RAM it took the pixel clock from
  87.7-94.0 MHz to 67.2-74.2 (seeds 1-8, the same trial top); with the frame's word registered first (one more step,
  everything delayed alike) it is 98.9-115.7. The system's clock is unchanged (61.4-63.8 against 60.1-65.6 MHz, all
  meeting 60): the CPU's side only gains three bits of the register.

## Steps

1. The ULX3S's present mode 0 on VGA: the header, the pins, a picture. **Done 22/12/2026**, with the colour display
   itself (`VIDEO` 2) rather than the present one: 60 MHz met by all 16 seeds (61.7-65.2), the pixel clock 98 MHz.
2. The new module in simulation: **done 21/12/2026.** `system/hardware/video_col_tb.v` checks every pixel of each mode, the
   window, the actions, the starts, the inks and the cursor against a model, for 64 and 128 KB; `software/coltest.s`
   checks the ports from the CPU, and the present display programs pass on it in mode 0.
3. On the board: both signals and the switch between them, on both monitors. **Done 22/12/2026:** a test card in
   `MODE 9` and `MODE 15` (16 bars; ramps of grey, red, green and blue, then the eight colours), every ramp smooth and
   the colours right, on the Siemens and the Hanns-G; and a 1-pixel border round each of modes 8-15, all four sides
   seen. The Hanns-G at first lost the last line of the 720 x 400 signal (the bottom of the border in `MODE 13` and `14`,
   whose pixel rows are one line each) until its picture was moved by hand; the signal is the standard's (VESA's
   porches), as `video_col_tb.v` checks by finding the picture from the syncs as a monitor does.
4. The ROM's calls, then the CLI at 80 columns. The calls: **done 21/12/2026** in simulation (`doc/firmware.md` describes
   them). The CLI: **done 22/12/2026**, in mode 5 (80 x 50) where the build has it, its file manager sized from the mode. `software/colrom.b` tries text, pens, actions, lines, fills, triangles, screens, inks and scrolling in each
   mode; `software/coldemo.b` leaves a picture (`VIDEO=2 SIMARGS=+frame`, then `system/frame2png.py`, which now draws
   the colour display in its mode and inks). The present tests pass with both displays and with none.
5. BASIC, then the documents. `MODE`, `COLOUR`, `GCOL`, `VDU 19` and `20` and `POINT`: **done 22/12/2026** in simulation
   (`doc/basic.md`); `system/colbasic.sh` checks each mode's size and colours, the actions and the palette by `POINT`.

Steps 2 and 4 don't need the header.

## Decided (21/12/2026)

- All eight modes, mode 4 included: the BBC's 20-column programs need it, and it has room for three screens.
- BASIC's `MODE` keeps the BBC's numbers, as in the table above; `MODE 8` is 512 x 256 on both boards. BASIC starts in
  the CLI's mode (22/12/2026: 80 x 50 on the ULX3S).
- The frame is 64 KB, its size a build parameter.
- The CLI at 80 x 50 in 2 colours (ROM mode 5) where the build has it, 64 x 32 on the Tang Nano (22/12/2026); its file
  manager (`software/fm.h`) takes its size from the mode.
- Flashing inks are in the hardware.

Teletext, the BBC's `MODE 7`, is parked (23/12/2026). It is the only one of the BBC's modes with a hardware character
generator (40 x 25 codes, 1 KB, and the SAA5050's ROM), and its point there was to save memory, which this system has
plenty of. Its programs get 40 columns, as in the table above, without its control codes. It would be worth having only
to show pages from a Prestel or teletext service.
