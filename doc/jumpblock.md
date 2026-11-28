# The OPC7 system's jump block (design, 26/11/2026)

The system's firmware interface, organised like the Amstrad CPC's firmware jump
block: every call the ROM offers is a fixed slot, grouped into packs, with its registers in and out
documented here. It replaces the BBC MOS entry points (0x00C8-0x00F4) and the screen table at
0x0400, which stay only until the programs use the new syslib (phase 5b). Nothing here is built
yet.

## Where it is

- **The jump block: 0x0800-0x09FF in the ROM**, room for 16 packs of 32 one-word slots, 8 of them
  used below. A pack's calls are numbered from its base; new calls go at the end of their pack, so
  a slot never moves.
- **The routines: 0x0A00 up** (the free ROM is 0x0800-0x0FFF, 2048 words), and anywhere else.
- **Each slot jumps through a vector in RAM:** `lld pc, VEC+k`, one word. `sys_init` fills the
  vectors from a table in the ROM at reset. A program redirects a call by storing a new address in
  its vector (`KL SET VECTOR`); the old one comes back, so the new routine can pass calls on. This
  is the CPC's RAM jump block, done with data rather than code, so it needs no cache invalidation.
  It costs one load per call (about 2 cycles from the data cache), against `lmov pc` direct.
- **Only defined calls have vectors:** k numbers the calls in the order they are added, so the
  vector table grows with the calls, not with the 256 slots.

## The system space (0xFFF00-0xFFFFF), rearranged

| Words | Use |
|---|---|
| 0xFFF00-0xFFF3F | variables: CON_ON, TICKS, the keyboard buffer's pointers, Escape... |
| 0xFFF40-0xFFF7F | the vectors (64: about 45 calls below, room to double) |
| 0xFFF80-0xFFFFF | the loader's stack (128 words, from 0xFFFFF down) |

If it fills, the system space grows down to 0xFFE00 and the program stack starts at 0xFFDFF.

## How a call is made

- `ljsr r13, SLOT` from assembler; from BCPL, through the syslib's platform file
  (`system/opc7sys_plat.s`, whose `__plat_wrch`, `__plat_rdch` and `__plat_cputime` become CON WRCH,
  CON RDCH and KL TIME PLEASE), and the BCPL routines in
  `opc7sys.h`, which take their arguments in the usual way and load the registers.
- Arguments in r1-r5 (in order); results in r1, then r2, r3.
- Status in the carry flag where a call can fail or find nothing (as on the CPC): C set means
  done or found, C clear means not (no character, a full FIFO).
- A call may change r1-r7 and the flags; it keeps r8-r12 and r14 (the stack, which it may use),
  and returns with `mov pc, r13`. (BCPL's register variables, r5-r8 in code from bcplcgopc7.b,
  are saved by the syslib around the call, as now.)
- Calls don't enable or disable interrupts, except those of the KL pack that say so.

## The packs

Slot addresses are 0x0800 + 32 x pack + n. Those marked *later* are reserved for what is planned.

### 0x0800 KL: kernel (pack 0)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | KL VERSION | | r1 version, r2 platform id | sys_platform's answer |
| 1 | KL TIME PLEASE | | r1 ms since reset | the 1 kHz tick: sys_cputime |
| 2 | KL TIME SET | r1 ms | | |
| 3 | KL DELAY | r1 ms | | waits on the tick: sys_delay |
| 4 | KL CYCLES | | r1 cycles since reset | the timer block's counter |
| 5 | KL CLOCK | | r1 clock in kHz | |
| 6 | KL FLUSH CACHES | r1 bits (1 instruction, 2 data) | | I/O 0x30 |
| 7 | KL SET VECTOR | r1 call number k, r2 address | r1 the old address | redirection |
| 8 | KL SET INTERRUPT | r1 source, r2 handler (0: none) | r1 the old handler | a program's own handler for a source (UART RX, timer 2); called from int_handler with r1 the source, may use r1-r4 |
| 9 | KL ADD TICKER | r1 block, r2 period ms | | *later*: the CPC's ticker events, a routine run from the tick |
| 10 | KL DEL TICKER | r1 block | | *later* |

### 0x0820 TXT: text screen (pack 1)

| n | Name | In | Out | Now |
|---|---|---|---|---|
| 0 | TXT OUTPUT | r1 char | | `wrch` at 0x0400: 8 backspace, 9 tab, 10 new line, 12 clear, 13 return |
| 1 | TXT CLEAR | | | 0x0401 |
| 2 | TXT DRAW CHAR | r1 char (0-255), r2 col, r3 row | | 0x0402: the cursor left alone |
| 3 | TXT SCROLL | | | 0x0403 |
| 4 | TXT SET CURSOR | r1 col, r2 row | | `scrgoto` in devices.b |
| 5 | TXT GET CURSOR | | r1 col, r2 row | |
| 6 | TXT CUR ON | | | `scrcursor(TRUE)` |
| 7 | TXT CUR OFF | | | |
| 8 | TXT SET COLOURS | r1 fg, r2 bg, r3 border (each 0-7) | | `scrcolours` |
| 9 | TXT GET COLOURS | | r1 fg, r2 bg, r3 border | |

### 0x0840 GRA: graphics (pack 2)

| n | Name | In | Out | Now |
|---|---|---|---|---|
| 0 | GRA PLOT | r1 x, r2 y, r3 on | | `plot` in devices.b, moved to the ROM |
| 1 | GRA TEST | r1 x, r2 y | r1 the pixel | |
| 2 | GRA LINE | r1 x0, r2 y0, r3 x1, r4 y1, r5 on | | `drawline` |
| 3 | GRA FILL RECT | r1 x, r2 y, r3 w, r4 h, r5 on | | *later* |

### 0x0860 SCR: the display (pack 3)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | SCR PRESENT | | r1 1 if there is a display; C the same | the control register reads 0 without one |
| 1 | SCR ON | | | |
| 2 | SCR OFF | | | |
| 3 | SCR WAIT FLYBACK | | | the CPC's MC WAIT FLYBACK: until vertical blanking starts |
| 4 | SCR SET MODE | r1 mode | | *later*: if a build has more than one |

### 0x0880 KM: keyboard (pack 4)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | KM READ CHAR | | r1 char; C set if there was one | doesn't wait |
| 1 | KM WAIT CHAR | | r1 char | |
| 2 | KM TEST ESCAPE | | C set if Escape was pressed since the last call | clears it |
| 3 | KM GET SHIFT | | r1 bits: shift, ctrl, alt, caps lock | PS/2 only |
| 4 | KM FLUSH | | | empties the buffer |
| 5 | KM SET LEDS | r1 bits | | *later*: needs the PS/2 transmitter |

Codes 0x80 up for the cursor, function and editing keys: a table to agree with the keyboard work.

### 0x08A0 SIO: the UART (pack 5, our own)

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | SIO READ CHAR | | r1 byte; C set if there was one | doesn't wait |
| 1 | SIO WAIT CHAR | | r1 byte | READCHAR now |
| 2 | SIO WRITE CHAR | r1 byte | | waits for room: WRITECHAR now |
| 3 | SIO TEST | | r1 status: bit 0 room, bit 1 data | |
| 4 | SIO FLUSH | | | empties both FIFOs |

### 0x08C0 CON: the console (pack 6, our own)

The CPC's console is TXT OUTPUT and KM WAIT CHAR; this system has the UART too, so the console
joins them. BCPL's wrch and rdch, and the loader, use these.

| n | Name | In | Out | Notes |
|---|---|---|---|---|
| 0 | CON WRCH | r1 char | | to the UART, and to the screen if CON_ON |
| 1 | CON RDCH | | r1 char | from the UART or the keyboard, whichever has one |
| 2 | CON READ CHAR | | r1 char; C set if there was one | doesn't wait |
| 3 | CON SET OUTPUT | r1 bits: 1 UART, 2 screen | r1 the old ones | CON_ON, generalised |

### 0x08E0 IO: I/O for BCPL (pack 7, our own)

BCPL has no IN or OUT, so these are calls (the 0x0404-0x0408 entries now).

| n | Name | In | Out |
|---|---|---|---|
| 0 | IO IN | r1 port | r1 value |
| 1 | IO OUT | r1 port, r2 value | |
| 2 | IO IN BLOCK | r1 port, r2 address, r3 n | |
| 3 | IO OUT BLOCK | r1 port, r2 address, r3 n | |
| 4 | IO FILL | r1 port, r2 value, r3 n | |

That uses 8 packs. The next devices (CPC-CPLINK, an SD card) would want packs of their own, in
0x0900-0x09FF.

## Fixed addresses after the change

| Address | What |
|---|---|
| 0x0000 | reset: to the loader |
| 0x0002, 0x0004 | interrupt vectors: to int_handler |
| 0x0800-0x09FF | the jump block (16 packs reserved, 8 used) |
| 0x0006-0x07FF, 0x0A00-0x0FFF | the routines, the loader and the font, anywhere in these |
| 0xFFF00-0xFFFFF | the system space, as above |

The loader at 0x0200 and the font at 0x0600 are no longer fixed: only the jump block is. The
font's address can be had from a call (TXT GET FONT, if a program wants it).

## Settled (26/11/2026)

1. Every call has a vector in RAM, so any of them can be redirected.
2. Status in the carry flag, as on the CPC; the syslib turns it into BCPL's convention.
3. The CPC's style of names (`TXT OUTPUT`), with labels such as `txt_output` in the source.
4. 16 packs reserved (0x0800-0x09FF), 8 used; the routines from 0x0A00.
