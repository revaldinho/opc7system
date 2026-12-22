# The OPC7 system's jump block (design 26/11/2026, built 28/11/2026)

The system's firmware interface, organised like the Amstrad CPC's firmware jump
block: every call the ROM offers is a fixed slot, grouped into packs, with its registers in and out
documented here. It replaced the BBC MOS entry points (0x00C8-0x00F4) and the screen table at
0x0400, which are gone. This file is the design and its record; the reference for programmers,
each call in the CPC Firmware Guide's style with examples for BASIC's assembler, is
[firmware.md](firmware.md).

## Where it is

- **The jump block: 0x0800-0x09FF in the ROM**, room for 16 packs of 32 one-word slots, 8 of them
  used below. A pack's calls are numbered from its base; new calls go at the end of their pack, so
  a slot never moves.
- **The routines: 0x0A00 up** (`system/firmware/opc7sys_rom.s`, then `system/firmware/opc7sys_screen.s`).
- **Each slot jumps through a vector in RAM:** `lld pc, JV+k`, one word. `jb_init` fills the
  vectors from a table (`jb_defaults`, copied from the table ROM to RAM) at reset and at the loader's `g`, so a program
  never inherits another's redirection. A program redirects a call by storing a new address in
  its vector with `KL SET VECTOR`; the old one comes back, so the new routine can pass calls on. This
  is the CPC's RAM jump block, done with data rather than code, so it needs no cache invalidation.
  It costs one load per call (about 2 cycles from the data cache), against `lmov pc` direct.
- **Only defined calls have vectors:** k numbers the calls in the order of the table, so the
  vector table grows with the calls, not with the 256 slots.
- **One table makes it all:** `system/mkjump.py` writes the slots (`firmware/opc7sys_jump.s`), their
  addresses for assembler (`firmware/opc7sys_slots.s`, assembled with the ROM and every program) and for
  BCPL (`software/opc7sys_slots.h`), so they can't disagree.

## The system space (0xFFE00-0xFFFFF)

| Words | Use |
|---|---|
| 0xFFF00 | CON_ON: the loader's own output to the screen too |
| 0xFFF01 | TICKS: milliseconds since reset (the 1 kHz tick) |
| 0xFFF02 | SCR_FLAG: 1 if there is a display (found at reset and at each g) |
| 0xFFF03 | CON_OUT: CON WRCH's outputs (bit 0 the UART, bit 1 the screen) |
| 0xFFF04-05 | JB_R2, JB_R3: the last BCPL call's r2 and r3 |
| 0xFFF06 | CLI_RUN: not 0 while a CLI runs a program (its end returns instead of halting) |
| 0xFFF07 | SD_STATE: the SD card's state (the SD pack) |
| 0xFFF08-0F | INT_H: a program's handler for each interrupt source (0: none) |
| 0xFFF10-24 | the keyboard: its buffer (16), its pointers, decoder state, modifiers, Escape |
| 0xFFF25-26 | CLI_CWD, CLI_LINE: while CLI_RUN, the CLI's current directory and the command's line (BCPL strings) |
| 0xFFF27 | SCR_MODE: the screen mode |
| 0xFFF28-2A | GRA_COL, GRA_ACT, GRA_OP: the graphics pen's colour and action, and what it does to a pixel |
| 0xFFF2B-2C | INT2_V, INT2_H: the second interrupt line's vector and a program's handler for it (14/12/2026) |
| 0xFFF2D-34 | KM_KEYS: the keys held, a bit a key number (KM TEST KEY, 14/12/2026) |
| 0xFFF35 | TXT_INV: text's background, 0 or all ones (TXT SET INVERSE, 16/12/2026) |
| 0xFFF36-3F | free, for more variables |
| 0xFFF40-0xFFF7F | unused: the vectors until 21/12/2026 (an older CLI.BIN saves and restores them, harmlessly) |
| 0xFFF80-0xFFFFF | the loader's stack (128 words, from 0xFFFFF down) |
| 0xFFE00-0xFFE7F | the vectors (128: 71 calls now; at 0xFFF40, 64 of them, until 21/12/2026) |
| 0xFFE80 | SCR_COL: 1 if the colour display's routines are in use (21/12/2026) |
| 0xFFE81-84 | SCR_COLS, SCR_ROWS, SCR_H, SCR_BPP: the mode's text columns and rows, height, bits a pixel |
| 0xFFE85-86 | TXT_PEN, TXT_PAPER: text's inks (TXT SET PEN, TXT SET PAPER) |
| 0xFFE87 | SCR_TOP: how far text has scrolled the colour display's screens |
| 0xFFE88-89 | SCR_SHOWN, SCR_DRAWN: the screens shown and drawn (SCR SET SCREENS) |
| 0xFFE8A-FF | free, for more variables |

They are all in `system/firmware/opc7sys_defs.s`, with the I/O ports. The space grew down to 0xFFE00 for the colour
display (21/12/2026), and the program stack now starts at 0xFFDFF (0xFFEFF before).

## How a call is made

- `ljsr r13, SLOT` from assembler (`ljsr r13, TXT_OUTPUT`).
- Arguments in r1-r5 (in order); results in r1, then r2, r3.
- Status in the carry flag where a call can fail or find nothing (as on the CPC): C set means
  done or found, C clear means not. Such calls also say it in r1 (-1 for no character, 0 for a
  refusal), so that BCPL, which can't see C, needn't.
- A call may change r1-r7 and the flags; it keeps r8-r12 and r14 (the stack, which it may use),
  and returns with `mov pc, r13`. The SIO and CON calls, KL TIME PLEASE and KL CYCLES change only r1,
  r2 and the flags, so that the syslib's platform file (`system/firmware/opc7sys_plat.s`) can be plain
  jumps to CON WRCH, CON RDCH and KL TIME PLEASE.
- Calls don't enable or disable interrupts, except those of the KL pack that say so.
- From BCPL (`software/devices.b`, `opc7sys.h`): a call with one argument or none is
  `sys(Sys_ext, SLOT, a)`, since the syslib's Sys_ext gives the routine its first argument in r1.
  One with more is `callrom(SLOT, a, b, c, d, e)`: `sys(Sys_ext, JB_BCPL, SLOT, a...)`, where
  JB_BCPL (0x09E0) is a bridge that loads r1-r5 and leaves the call's r2 and r3 in JB_R2 and JB_R3
  (`callr2()`, `callr3()`).

## The packs

Slot addresses are 0x0800 + 32 x pack + n. Those marked *later* are reserved for what is planned.

### 0x0800 KL: kernel (pack 0)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | KL VERSION | | r1 version (0x0100), r2 platform id (0x0700) | sys_platform's answer |
| 1 | KL TIME PLEASE | | r1 ms since reset | the 1 kHz tick: sys_cputime |
| 2 | KL TIME SET | r1 ms | | |
| 3 | KL DELAY | r1 ms | | waits on the tick (interrupts must be on) |
| 4 | KL CYCLES | | r1 cycles since reset | the timer block's counter |
| 5 | KL CLOCK | | r1 clock in kHz | |
| 6 | KL FLUSH CACHES | r1 bits (1 instruction, 2 data) | | I/O 0x30 |
| 7 | KL SET VECTOR | r1 a call's slot, r2 address | r1 the old address; C | redirection; not a slot: r1 0, C clear |
| 8 | KL SET INTERRUPT | r1 source (0-8; 8 the CPU's int_b[1]), r2 handler (0: none) | r1 the old handler; C | a program's own handler for a source, which is enabled while it has one; sources 1 (the tick) and 4 (the keyboard) refused |
| 9 | KL ADD TICKER | r1 block, r2 period ms | | *later*: the CPC's ticker events, a routine run from the tick |
| 10 | KL DEL TICKER | r1 block | | *later* |

A handler is called by the ROM's interrupt handler with `jsr r13`, r1 the source and interrupts
off; it must clear its event (write its bit to the pending register, or read the UART for its
sources), may change r1-r4 and the flags only, and returns with `mov pc, r13`. A source that comes
without a handler is masked off. A handler must not use the multiply/divide unit (I/O 0x90-0x9F): the
program it interrupts may be between starting an operation and reading its result, and the library's
multiply and divide rely on that. A handler that must use it first reads A, LO and HI (reading LO
or HI waits for an operation in progress to finish), and writes them back before it returns.

### 0x0820 TXT: text screen (pack 1)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | TXT OUTPUT | r1 char | | 8 backspace, 9 tab, 10 new line, 12 clear, 13 return; wraps and scrolls; keeps all registers (09/12/2026), calling TXT OUTPUT RAW through its slot |
| 1 | TXT CLEAR | | | the cursor to the top left |
| 2 | TXT DRAW CHAR | r1 char (0-255), r2 col, r3 row | | the cursor left alone |
| 3 | TXT SCROLL | | | up a line |
| 4 | TXT SET CURSOR | r1 col, r2 row | | |
| 5 | TXT GET CURSOR | | r1 col (64: a line just filled), r2 row | |
| 6 | TXT CUR ON | | | shown, blinking |
| 7 | TXT CUR OFF | | | |
| 8 | TXT SET COLOURS | r1 fg, r2 bg, r3 border (each 0-7) | | 4 red, 2 green, 1 blue |
| 9 | TXT GET COLOURS | | r1 fg, r2 bg, r3 border | |
| 10 | TXT OUTPUT RAW | r1 char | | TXT OUTPUT without keeping the registers (09/12/2026): BCPL's |
| 11 | TXT SET MATRIX | r1 char (0-255), r2 rows 0-3, r3 rows 4-7 | C: done | the font in RAM, past its write protection (14/12/2026) |
| 12 | TXT GET MATRIX | r1 char (0-255) | r1 rows 0-3, r2 rows 4-7; C | |
| 13 | TXT SET INVERSE | r1 0 normal, else inverse | | text, clearing and scrolling; SCR SET MODE ends it (16/12/2026) |

### 0x0840 GRA: graphics (pack 2)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | GRA PLOT | r1 x, r2 y, r3 mode | | mode 0 clear, 2 invert, 4 the pen, 5 nothing, else set (so BCPL's TRUE sets); off the frame: nothing |
| 1 | GRA TEST | r1 x, r2 y | r1 the pixel (1 or 0) | 0 off the frame |
| 2 | GRA LINE | r1 x0, r2 y0, r3 x1, r4 y1, r5 mode | | Bresenham's, as `drawline` in devices.b was |
| 3 | GRA FILL RECT | r1 x, r2 y, r3 w, r4 h, r5 mode | | the frame's part; none if w or h < 1 |
| 4 | GRA FILL TRIANGLE | r1 address of x0, y0, x1, y1, x2, y2; r2 mode | | edges as GRA LINE's, each row filled between them; 512 words of stack |
| 5 | GRA SET PEN | r1 colour, r2 action | | BBC BASIC's GCOL actions: 0 store, 1 OR, 2 AND, 3 EOR, 4 invert, else leave; for mode 4 |
| 6 | GRA GET PEN | | r1 colour, r2 action | |

Coordinates are pixels, 0, 0 at the top left. The pen (05/12/2026) is for BBC-style colour: with one bit a
pixel a colour's bit 0 is the pixel (as in the BBC Micro's two-colour modes), so GRA SET PEN works out
whether mode 4 sets, clears, inverts or leaves a pixel. At reset, at each g and at SCR SET MODE the pen
is colour 1, action 0 (it sets).

### 0x0860 SCR: the display (pack 3)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | SCR PRESENT | | r1 1 if there is a display; C the same | found at reset and at each g (the control register reads 0 without one) |
| 1 | SCR ON | | | |
| 2 | SCR OFF | | | |
| 3 | SCR WAIT FLYBACK | | | the CPC's MC WAIT FLYBACK: until vertical blanking starts (at once without a display) |
| 4 | SCR SET MODE | r1 mode | r1 1, C set; not a mode of this build: r1 0, C clear | the screen cleared, the pen reset |
| 5 | SCR GET MODE | | r1 mode | |
| 6 | SCR MODE INFO | r1 mode | r1 width, r2 height, r3 bits a pixel, C set; not a mode of this build: 0s, C clear | |

The Tang Nano's build has mode 0 only: 512 x 256, one bit a pixel (64 x 32 characters). A build with more
frame memory (the ECP5's) will have more modes; programs should ask SCR MODE INFO rather than assume.

### 0x0880 KM: keyboard (pack 4)

The PS/2 keyboard (30/11/2026): `opc7_ps2.v` receives its bytes (I/O 0x70, interrupt source 4), and
the ROM's km_irq (`system/firmware/opc7sys_km.s`) decodes scan code set 2 into characters in a 16
entry buffer in the system space, which these calls read. The parallel ASCII keyboard, later, will
have its own receiver and source and fill the same buffer, so programs don't see which it is. CON
READ CHAR takes the keyboard's characters before the UART's.

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | KM READ CHAR | | r1 char, C set; none: r1 -1, C clear | doesn't wait; changes r1, r2 only |
| 1 | KM WAIT CHAR | | r1 char | |
| 2 | KM TEST ESCAPE | | r1 1, C set if Escape was pressed since the last call, else 0 | clears it |
| 3 | KM GET SHIFT | | r1 bits: 1 Shift, 2 Ctrl, 4 Alt, 8 Caps Lock | PS/2 only |
| 4 | KM FLUSH | | | empties the buffer |
| 5 | KM TEST KEY | r1 key number (0-255) | r1 1 if held, else 0; C | 14/12/2026: the PS/2 set 2 code, 0x80 + it for an extended key; PS/2 only |
| 6 | KM SET LEDS | r1 bits | | *later*: needs the PS/2 transmitter |

The characters: ASCII, shifted by Shift (letters by Shift or Caps Lock, not both); Ctrl makes
0x40-0x7F into 0x00-0x1F (Ctrl+C is 3). Backspace 8, Tab 9, Enter 13, Esc 27, and for
the keys without ASCII: 0x80 up, 0x81 down, 0x82 left, 0x83 right, 0x84 Home, 0x85 End, 0x86 Page
Up, 0x87 Page Down, 0x88 Insert, 0x89 Delete (127 until 10/12/2026), 0x91-0x9C F1-F12. The keypad gives its digits and symbols. The
layout (UK; US as an option) is a table, `system/mkkeys.py`; the pound and not signs are
Latin-1 0xA3 and 0xAC, as the font has them.

### 0x08A0 SIO: the UART (pack 5, our own)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | SIO READ CHAR | | r1 byte, C set; none: r1 -1, C clear | doesn't wait |
| 1 | SIO WAIT CHAR | | r1 byte | |
| 2 | SIO WRITE CHAR | r1 byte | | waits for room |
| 3 | SIO TEST | | r1 status: bit 0 room, bit 1 data | |
| 4 | SIO FLUSH | | | empties both FIFOs |

### 0x08C0 CON: the console (pack 6, our own)

The CPC's console is TXT OUTPUT and KM WAIT CHAR; this system has the UART too, so the console
joins them. BCPL's wrch and rdch use these (the syslib's platform file).

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | CON WRCH | r1 char | | to the outputs in CON_OUT, through their slots |
| 1 | CON RDCH | | r1 char | waits on CON READ CHAR |
| 2 | CON READ CHAR | | r1 char, C set; none: r1 -1, C clear | the keyboard's (KM READ CHAR), else the UART's |
| 3 | CON SET OUTPUT | r1 bits: 1 UART, 2 screen | r1 the old ones | the UART and any screen at reset and at each g (22/12/2026; the UART alone at g before) |
| 4 | CON TEST ESCAPE | | r1 1, C set if Esc came from the keyboard or the UART since the last call, else 0 | the UART's waiting bytes taken into the keyboard's buffer first, while it has room (22/12/2026) |

The loader keeps its own output to the screen (CON_ON), apart from CON_OUT, and calls the screen's
routine directly rather than through TXT OUTPUT's slot: the loader must work whatever RAM holds, the
vectors included (30/11/2026). jb_init sets everything in the system space a program relies on at
reset and at each g.

### 0x08E0 IO: I/O for BCPL (pack 7, our own)

BCPL has no IN or OUT, so these are calls.

| n | Name | In | Out |
|---|---|---|---|
| 0 | IO IN | r1 port | r1 value |
| 1 | IO OUT | r1 port, r2 value | |
| 2 | IO IN BLOCK | r1 port, r2 address, r3 n | |
| 3 | IO OUT BLOCK | r1 port, r2 address, r3 n | |
| 4 | IO FILL | r1 port, r2 value, r3 n | |

### 0x0900 SD: the SD card (pack 8, our own; 03/12/2026)

The TF slot's card in SPI mode (`system/firmware/opc7sys_sd.s`; `doc/storage.md`). The state is
SD_STATE: cleared at reset, kept at each g, so a program needn't start the card again.

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | SD INIT | | r1 the state, C set; failed: r1 0, C clear, r2 step * 256 + the byte that was wrong | steps: 1 CMD0, 2 CMD8, 3 ACMD41, 4 CMD58, 5 CMD16; up to about 2 s |
| 1 | SD READ BLOCK | r1 block number, r2 address | r1 1, C set; failed: r1 0, C clear, r2 the error | 128 words, BCPL's byte order (buf%i is byte i); errors: 0 not started, 0x1nn R1, 0x2nn error token, 0x300 timeout |
| 2 | SD STATUS | | r1 the state | 0 not started, else bit 0 ready, bit 1 SDHC, bit 2 version 2 |
| 3 | SD WRITE BLOCK | r1 block number, r2 address | r1 1, C set; failed: r1 0, C clear, r2 the error | 128 words written as the block, done when it returns (04/12/2026); errors: 0 not started, 0x1nn R1, 0x2nn the data response, 0x300 busy too long |

SD WRITE BLOCK was added at the pack's end (04/12/2026, storage.md section 6). SDSC cards (byte
addresses, version 1 or 2) are handled: SD READ BLOCK takes a block number for every card.

That uses 9 packs. The next devices (CPC-CPLINK) would want packs of their own, in 0x0920-0x09DF;
0x09E0 is JB_BCPL.

## Fixed addresses

| Address | What |
|---|---|
| 0x0000 | reset: to the loader |
| 0x0002, 0x0004 | interrupt vectors: to int_handler; 0x0004 through INT2_V (14/12/2026) |
| 0x0010-0x01FF | the boot from the SD card (opc7sys_boot.s, 04/12/2026) |
| 0x0800-0x09FF | the jump block (16 packs reserved, 9 used; JB_BCPL at 0x09E0) |
| 0xFFF00-0xFFFFF | the system space, as above |

Everything else may move: the loader at 0x0200 and the routines from 0x0A00 (to 0x0F48 now,
14/12/2026; the ROM is 8K words since 05/12/2026, to 0x1FFF, so programs start at 0x2000). The ROM
holds code only since 14/12/2026: its tables (the font, the keyboard's, the strings,
`jb_defaults` and `jb_packs`) are in the table ROM in I/O space, copied to RAM from 0 at reset and at `g`, the font
at a fixed address, FONT (0). sysimg.py fails a ROM in which two parts were assembled over each other.

## Settled (26/11/2026)

1. Every call has a vector in RAM, so any of them can be redirected.
2. Status in the carry flag, as on the CPC; the syslib turns it into BCPL's convention.
3. The CPC's style of names (`TXT OUTPUT`), with labels such as `txt_output` in the source.
4. 16 packs reserved (0x0800-0x09FF), 8 used; the routines from 0x0A00.

## Built (28/11/2026)

5. KL SET VECTOR takes the call's slot. Its vector's number was read from the slot's own word; since
   14/12/2026 (the ROM is never read as data) it comes from `jb_packs`, a word a pack in the tables (the
   pack's calls << 16 | its first vector's number), which mkjump.py writes with the slots.
6. The SIO and CON calls, KL TIME PLEASE and KL CYCLES keep r3-r7, for the syslib.
7. JB_BCPL, the bridge for BCPL's calls with more than one argument.
8. CON_OUT apart from the loader's CON_ON; the vectors, CON_OUT and the handlers reset at each g.
9. GRA PLOT's mode: 0 clear, 2 invert, else set. The KM pack empty until the keyboards (PS/2: 30/11/2026).
10. Tests: `software/jbtest.b` (with or without the display) and `software/jbint.s` (a
    program's interrupt handler).
