# The OPC7 System Firmware Guide

A reference to the boot ROM's routines, written in the style of the Amstrad CPC 464/664/6128
Firmware Guide: each call is listed with its slot address, what it does, its entry and exit
conditions, and the calls related to it. The design behind the jump block and its history are in
[jumpblock.md](jumpblock.md); the SD card and the filesystem in [storage.md](storage.md); BASIC in
[basic.md](basic.md). (07/12/2026; the jump block version 1.0, KL VERSION's 0x0100.)

## 1. Conventions

### Addresses and slots

All addresses are **word addresses**: OPC7 memory is 32-bit words, and the ROM, the jump block and
the system space are counted in words. (So are BASIC's `CALL`, `USR`, `P%` and assembler labels;
its `DIM` space and `?`/`!` work in bytes, so a word address times 4 is a byte address there.)

Every call is a **slot** in the jump block at 0x0800-0x09FF, in packs of 32: slot = 0x0800 + 32 *
pack + n. A slot is one instruction, `lld pc, JV+k`, which jumps through the call's vector in RAM
(0xFFE00 up; 0xFFF40 until 21 December 2026), so any call can be redirected (KL SET VECTOR). Slots never move: new calls are added
at the end of their pack.

### Making a call

```
        ljsr    r13, TXT_OUTPUT         # the call; returns to the next instruction
```

- **Entry:** arguments in r1, r2, r3, r4, r5, in that order. The link is r13.
- **Exit:** results in r1, then r2 and r3. Calls that can fail, or find nothing, also give the
  **carry flag**: C set means done or found, C clear means not. They say it in r1 as well (-1 for
  no character, 0 for a refusal), for languages that can't see the flags.
- **Registers:** each call's entry says exactly which registers it changes, always among r1-r7,
  and the flags; it **keeps every other register**, r8-r12 and r14 among them. So a program can
  keep values in the registers a call leaves alone rather than push them: TXT SET CURSOR changes
  only r1 and r2, CON WRCH only r2, and TXT OUTPUT none at all (as the CPC's). A call may use the
  stack below r14 (descending; see section 3), and returns with `mov pc, r13`.
- **Where the lists come from:** the ROM's own code (10/12/2026). `system/fwregs.py` follows every
  path of each call's routine through the assembled ROM, into the routines it calls, and counts a
  register as changed unless the routine puts back the caller's value from the stack before it
  returns; `fwregs.py --check` compares its findings with this guide's entries, so a change to the
  ROM that makes a call change more is caught. A routine that replaces a call (KL SET VECTOR) must
  change no more than its call's entry gives, since other calls (CON WRCH, TXT OUTPUT) rely on it.
- **Interrupts:** calls neither enable nor disable interrupts, except KL SET INTERRUPT (briefly).
  The 1 kHz tick runs with interrupts on, so the KL timing calls and KM WAIT CHAR need them on.
- **Without a display** (a build or board without one), the TXT, GRA and SCR calls do nothing
  visible and read 0; SCR PRESENT says which.

### Names

Calls are named as on the CPC, a pack's three letters then the routine: TXT OUTPUT. In assembler
the slot names are `TXT_OUTPUT` and so on (`system/firmware/opc7sys_slots.s`, assembled with every
program); in BCPL, the same names from `software/opc7sys_slots.h`; in BASIC, any variable holding
the address (section 3).

## 2. The memory map

The boot ROM holds code only, and is reached only by instruction fetches. The same addresses read
as data are RAM, reserved for the system: its tables, copied there from the table ROM (I/O
0x2000-0x23FF) at reset and at the loader's `g` (since 14 December 2026).

| Words | What |
|---|---|
| 0x00000 | reset: to the loader (instructions) |
| 0x00002, 0x00004 | the interrupt vectors (instructions) |
| 0x00010-0x001FF | the boot from the SD card |
| 0x00200 | the loader (the UART monitor: `g`, memory, hex loading) |
| **0x00800-0x009FF** | **the jump block** (16 packs reserved, 9 used; JB_BCPL at 0x009E0) |
| 0x00A00-0x01FFF | the routines (the ROM is 8K words) |
| **0x00000-0x001FF** (data) | **the font** in RAM (FONT): two words a character, rows 0-3 then 4-7, the first row in the top byte |
| 0x00200-0x003FF (data) | the keyboard's tables, the loader's strings and the jump block's defaults, in RAM |
| 0x00400-0x01FFF (data) | RAM, reserved for the system |
| 0x02000 up | a program and its data (the CLI runs programs at 0x20000) |
| 0xFFDFF down | a program's stack (r14 at the loader's `g`; 0xFFEFF until 21 December 2026) |
| 0xFFE00-0xFFE7F | the jump block's vectors (128) |
| 0xFFE80-0xFFEFF | more system variables (below) |
| 0xFFF00-0xFFF3F | the system variables (below) |
| 0xFFF40-0xFFF7F | unused: the vectors until 21 December 2026 (an older CLI.BIN still saves and restores them) |
| 0xFFF80-0xFFFFF | the loader's own stack |

Only the jump block, the reset and interrupt vectors, the font's RAM address and the system space
are fixed; the loader, the other tables and the routines may move between ROM versions, so call
through the slots, never the routines' own addresses.

### The write protection

Since 14 December 2026 the tables' RAM, 0x00000-0x01FFF, is write protected while bit 0 (WP) of
I/O 0x32 (`MEM_PROT`) is set, which the ROM does at reset and at each `g`, after copying the
tables. A data store there is then ignored, and bit 1 of `MEM_PROT` is set; it stays set until 1 is
written to it. This catches a block copy that runs too far, a runaway pointer, and BCPL's stores
through a null pointer (address 0 is the font), which would otherwise change the tables silently.
Reads are never protected.

A program may clear WP itself, with `out` to `MEM_PROT`, to change the tables (a whole font at once, for one;
TXT SET MATRIX changes a character), at its own risk; the next reset or `g` restores them and sets WP again. Writes to
`MEM_PROT`: bit 0 the new WP, bit 1 set to clear the dropped flag. The change applies from the next
store, even one straight after the `out`.

### The second interrupt line

The CPU's `int_b[1]` (14/12/2026) has the vector 0x0004, which jumps through INT2_V in the system
space. At reset and at each `g` INT2_V holds the ROM's handler, which calls a program's handler for
source 8 (KL SET INTERRUPT) like the controller's sources; without one it disables the line. A
program wanting the fastest response may point INT2_V at a handler of its own, which must keep every
register and end with `rti pc, pc`. The line reaches the CPU only while bit 0 of I/O 0x33 is set
(bit 1 reads whether its device wants it): the CPU has no mask for it, so the enable stops a device
without a handler from interrupting for ever. `int_b[1]` comes before `int_b[0]` if both are wanted.

### The system variables

Programs normally reach these through calls; those a program may read directly are marked *r*.

| Word | Name | What |
|---|---|---|
| 0xFFF00 | CON_ON | the loader's own output to the screen too |
| 0xFFF01 | TICKS | *r* milliseconds since reset (wraps after 49 days): KL TIME PLEASE |
| 0xFFF02 | SCR_FLAG | *r* 1 if there is a display: SCR PRESENT |
| 0xFFF03 | CON_OUT | CON WRCH's outputs: bit 0 the UART, bit 1 the screen |
| 0xFFF04-05 | JB_R2, JB_R3 | the last JB_BCPL call's r2 and r3 |
| 0xFFF06 | CLI_RUN | *r* not 0 while the CLI runs a program (its end returns to the CLI) |
| 0xFFF07 | SD_STATE | *r* the SD card's state: SD STATUS |
| 0xFFF08-0F | INT_H | a program's handler for each interrupt source: KL SET INTERRUPT |
| 0xFFF10-24 | KM_... | the keyboard's buffer and decoder |
| 0xFFF25 | CLI_CWD | *r* while CLI_RUN: the CLI's current directory, a BCPL string's word address |
| 0xFFF26 | CLI_LINE | *r* while CLI_RUN: the command's line, likewise |
| 0xFFF27 | SCR_MODE | *r* the screen mode: SCR GET MODE |
| 0xFFF28-2A | GRA_COL, GRA_ACT, GRA_OP | the graphics pen: GRA GET PEN |
| 0xFFF2B | INT2_V | the second interrupt line's vector (below) |
| 0xFFF2C | INT2_H | a program's handler for it, source 8: KL SET INTERRUPT |
| 0xFFF2D-34 | KM_KEYS | the keys held, a bit a key number: KM TEST KEY |
| 0xFFF35 | TXT_INV | text's background, 0 or all ones: TXT SET INVERSE |
| 0xFFE80 | SCR_COL | *r* 1 if the colour display's routines are in use (the ULX3S's colour display, any mode) |
| 0xFFE81-84 | SCR_COLS, SCR_ROWS, SCR_H, SCR_BPP | *r* the mode's text columns and rows, height in pixels, bits a pixel |
| 0xFFE85-86 | TXT_PEN, TXT_PAPER | text's inks: TXT GET PEN |
| 0xFFE87 | SCR_TOP | how far text has scrolled the colour display's screens, in eights of pixels |
| 0xFFE88-89 | SCR_SHOWN, SCR_DRAWN | the screens shown and drawn: SCR GET SCREENS |

At reset and at each `g` the ROM sets everything here a program relies on: the vectors to the
ROM's routines, CON WRCH to the UART and, with a display, the screen (22/12/2026; the UART alone at `g`
before), no interrupt handlers, the keyboard buffer empty, mode
0 and the pen colour 1, action 0. With the colour display, a mode, screens or scrolling a program
left are undone at `g`, and the screen cleared if there were any. The SD card's state is kept at `g`.

## 3. Calling the firmware

### From BASIC's assembler

BASIC's inline assembler (`[ ... ]`, [basic.md](basic.md)) assembles OPC7 code; `CALL` and `USR`
run it with `A%` to `G%` in r1 to r7 (as BBC BASIC for ARM passes `A%` to `H%` in R0 to R7; OPC7's
r0 is always 0), and `USR` returns r1. `CALL` and `USR` take a word address, as `P%` and labels are
(09/12/2026; a byte address before): `CALL label`, or `CALL code% DIV 4` for the start of a `DIM`med
block. So any firmware call, up to GRA LINE's five arguments, can be made straight from BASIC. Code called this way must keep r8-r12 and r14 and return with
`mov pc, r13`: the same rules as a firmware call, so a routine that makes no calls of its own just
uses r1-r7.

**Slot names.** BASIC has no names for the slots; put them in variables (lower-case names keep
clear of BASIC's keywords), from the table in section 5:

```
20 con_wrch=&8C0:kl_time_please=&801
```

**Tail calls.** A routine that only makes one call can jump to the slot: the firmware then
returns straight to BASIC through r13, and `USR` gives its r1.

```
10 kl_time_please=&801:kl_clock=&805
20 DIM code% 8:P%=code% DIV 4
30 [OPT 0
40 .ms lmov pc, kl_time_please
50 .khz lmov pc, kl_clock
60 ]
70 PRINT USR(khz);" kHz", USR(ms);" ms since reset"
```

A firmware call with more arguments works the same way, `A%` to `E%` in r1 to r5:

```
10 gra_line=&842
20 DIM code% 4:P%=code% DIV 4
30 [OPT 0:.line lmov pc, gra_line:]
40 MODE 0
50 FOR I%=0 TO 255 STEP 15
60 A%=0:B%=I%:C%=511:D%=255-I%:E%=1:CALL line:REM x0, y0, x1, y1, mode 1 (set)
70 NEXT
```

draws a fan of lines in the firmware's own pixel coordinates (0-511, 0-255, from the top left), not
BASIC's scaled BBC ones.

**Calls within a routine.** `ljsr r13, slot` overwrites r13, which holds the way back to BASIC,
and the call changes the registers its entry gives. So push r13 first, and keep anything that must
live across a call in a register the call leaves alone: CON WRCH changes only r2, so below r3 and r4
need no saving. Where r1-r7 aren't enough, use r8-r12, and push those too, since BASIC needs them
kept. The stack descends from r14: a push is
`mov r14, r14, -1` then `sto rX, r14, 1`; a pop is `ld rX, r14, 1` then `mov r14, r14, 1`
(the `PUSH` and `POP` macros of `opc/include/opc7/macros.s`, which BASIC's assembler doesn't have).

```
10 REM CON WRCH from the assembler: CALL chars prints CHR$A% to CHR$B%
20 con_wrch=&8C0
30 DIM code% 100
40 FOR pass=0 TO 2 STEP 2
50 P%=code% DIV 4
60 [OPT pass
70 .chars mov r14, r14, -1:sto r13, r14, 1  \ push r13 (CALL's return)
80 mov r3, r1:mov r4, r2, 1                 \ r3 from A%, r4 B%+1
90 .next mov r1, r3:ljsr r13, con_wrch      \ CON WRCH changes only r2
100 add r3, r0, 1:cmp r3, r4:nz.lmov pc, next
110 mov r1, r0, 10:ljsr r13, con_wrch
120 ld r13, r14, 1:mov r14, r14, 1          \ pop r13
130 mov pc, r13
140 ]
150 NEXT
160 A%=ASC"A":B%=ASC"Z":CALL chars
170 A%=48:B%=57:CALL chars
```

prints `ABCDEFGHIJKLMNOPQRSTUVWXYZ` and `0123456789` (both examples were run on the board,
07/12/2026, with byte addresses for `CALL` and `USR` then; this one, with r3 and r4 in place of
r8 and r9 pushed, in simulation 10/12/2026). Points to note:

- **Long jumps.** Programs, BASIC's included, run from SDRAM above word 0x7FFF, beyond the 16-bit
  forms' reach: jump within the code with `lmov pc, label` (with a predicate: `nz.lmov pc, label`)
  and call with `ljsr r13, label`.
- **Comments end at a colon**, as on the BBC: `\ a comment: more` makes `more` a statement.
- **Results in r2 and r3** (TXT GET CURSOR's row, for instance) can't come back through `USR`;
  store them (`lsto r2, result`, with `result` a word address in a `DIM`med block: its byte
  address `DIV 4`; then `!(result*4)` reads it) or return one in r1.
- **The instruction cache** is flushed by `CALL` and `USR` before they run the code, so freshly
  assembled code is safe to call.

### From BCPL

`software/devices.b` wraps the common calls (`scrclear`, `plot`, `drawline`...). Otherwise a call
with one argument or none is `sys(Sys_ext, SLOT, a)`, and one with more is
`callrom(SLOT, a, b, c, d, e)`, through JB_BCPL; `callr2()` and `callr3()` then give its r2 and
r3. BCPL can't see the carry flag, which is why such calls say the same in r1.

### JB_BCPL (0x09E0)

The bridge for BCPL: entered with r1 a slot and r2 the address of up to five arguments, it calls
the slot with them in r1-r5, returns its r1, and leaves its r2 and r3 in JB_R2 and JB_R3.
Assembler programs don't need it.

## 4. The calls

### KL: the kernel (pack 0, 0x0800)

#### KL VERSION (0x0800)
Ask which firmware this is.
- **Action:** gives the jump block's version and the platform.
- **Entry:** none.
- **Exit:** r1 the version (0x0100 for 1.0), r2 the platform id (0x0700, OPC7).
- **Registers:** changes r1-r2 and the flags; keeps the rest.
- **Notes:** BCPL's `sys(Sys_platform)` gives the same r2.

#### KL TIME PLEASE (0x0801)
Ask the time since reset.
- **Action:** gives the 1 kHz tick's count.
- **Entry:** none.
- **Exit:** r1 milliseconds since reset (or since KL TIME SET).
- **Registers:** changes r1 and the flags; keeps the rest.
- **Notes:** the count wraps after about 49 days. It is BCPL's `sys(Sys_cputime)`, and BASIC's
  `TIME` (in centiseconds).
- **Related:** KL TIME SET, KL CYCLES, KL DELAY.

#### KL TIME SET (0x0802)
Set the millisecond count.
- **Entry:** r1 the new count.
- **Registers:** only the flags change; every register is kept.
- **Related:** KL TIME PLEASE.

#### KL DELAY (0x0803)
Wait.
- **Action:** waits until the tick has counted r1 milliseconds.
- **Entry:** r1 the time in milliseconds.
- **Registers:** changes r2-r3 and the flags; keeps the rest.
- **Notes:** interrupts must be on (they are, unless a program has turned them off), or it waits
  for ever.
- **Related:** KL TIME PLEASE, SCR WAIT FLYBACK.

#### KL CYCLES (0x0804)
Ask the clock cycles since reset.
- **Exit:** r1 the timer block's cycle counter (32 bits, wrapping).
- **Registers:** changes r1 and the flags; keeps the rest.
- **Notes:** for timing short sections of code: cycles / KL CLOCK's kHz = milliseconds.
- **Related:** KL CLOCK, KL TIME PLEASE.

#### KL CLOCK (0x0805)
Ask the system clock's frequency.
- **Exit:** r1 the clock in kHz (81000 on the Tang Nano 20K build).
- **Registers:** changes r1 and the flags; keeps the rest.
- **Related:** KL CYCLES.

#### KL FLUSH CACHES (0x0806)
Invalidate the caches.
- **Entry:** r1 bits: 1 the instruction cache, 2 the data cache (3 both).
- **Registers:** only the flags change; every register is kept.
- **Notes:** needed after writing code that is then run (BASIC's `CALL` and `USR` do it). The data
  cache writes through, so flushing it only discards; it's for memory changed behind its back.

#### KL SET VECTOR (0x0807)
Redirect a call.
- **Action:** points the call's vector at a new routine; every later call of that slot, by any
  program or by the ROM itself, goes there.
- **Entry:** r1 the call's slot (for example 0x0820 for TXT OUTPUT), r2 the new routine's address.
- **Exit:** C set and r1 the old routine's address, so the new one can pass calls on to it with
  `ljsr` (or a tail `lmov pc`); not a slot: C clear, r1 0.
- **Registers:** changes r1, r3-r5 and the flags; keeps the rest.
- **Notes:** the new routine must keep the call's conventions. The vectors are reset at the next
  `g` (and reset), and the CLI puts back its own when a program it ran ends, so a program never
  inherits another's redirection. The CPC's equivalent is
  patching the RAM jump block; here the vector is data, so no cache flush is needed.

#### KL SET INTERRUPT (0x0808)
Give an interrupt source a handler.
- **Action:** stores the handler for the source and enables the source; a handler of 0 removes
  it and masks the source off.
- **Entry:** r1 the source, r2 the handler's address (0: none).
- **Exit:** C set and r1 the old handler; a source that can't have one: C clear, r1 0.
- **The sources:** 0 the UART has received a byte (a level: until it is read); 1 timer 1, the
  tick (refused: the ROM's); 2 timer 2 (an event); 3 the UART has room to send (a level); 4 the
  PS/2 keyboard (refused: the ROM's); 5-7 none yet; 8 the CPU's second interrupt line, `int_b[1]`
  (14/12/2026: no device drives it yet), enabled at I/O 0x33 while it has a handler.
- **The handler** is called by the ROM's interrupt handler with `jsr r13`, r1 the source and
  interrupts off. It must clear its event (write its bit, 1 << source, to the pending register,
  I/O 0x50; or for the UART's levels, read or fill the UART; for source 8, at its device), may
  change r1-r4 and the flags only, and returns with `mov pc, r13`. Handlers are removed at the next `g`, and when a program the CLI ran ends (the CLI also stops
  timer 2).
- **Registers:** changes r1-r3, r7 and the flags; keeps the rest.
- **Related:** KL SET VECTOR.

### TXT: the text screen (pack 1, 0x0820)

The text screen is 64 columns by 32 rows of 8 x 8 characters, on the 512 x 256 display; with the colour
display, the mode's pixels in 8 x 8 cells (80 x 50 in mode 5, the CLI's). The cursor is (column, row) from
(0, 0) at the top left. Column 64 (the width) means "a line just filled": the new
line is taken with the next character, so a full line followed by a new line makes one new line.

#### TXT OUTPUT (0x0820)
Write a character, obeying control codes.
- **Action:** draws the character at the cursor and moves it on, wrapping at the right and
  scrolling at the bottom; or obeys a control code.
- **Entry:** r1 the character (its low 8 bits).
- **Control codes:** 8 back a column, from the first to the last of the row above (as the BBC's
  VDU 8, so a line that has wrapped can be edited; 10/12/2026), not past the top left; 9 to the next multiple of 8;
  10 new line (the start of the next, scrolling at the bottom); 12 clear the screen, cursor home;
  13 the start of the line. Other codes below 32 do nothing. 32-255 are drawn (the font has
  Latin-1, so 0xA3 is the pound sign).
- **Registers:** only the flags change; every register is kept.
- **Notes:** it keeps r1 too (09/12/2026; it used to change r1-r7, so callers pushed and popped
  around it, CON WRCH among them). This is the screen alone; CON WRCH is the console (screen and/or UART). It saves the
  registers and calls TXT OUTPUT RAW through its slot, so redirecting TXT OUTPUT RAW (KL SET VECTOR)
  redirects this, CON WRCH and BCPL's `SCREEN:` too, and its replacement may change what TXT OUTPUT
  RAW's entry gives.
  A routine replacing TXT OUTPUT itself must keep the registers: CON WRCH relies on it. Keeping them
  costs 27 cycles a character over TXT OUTPUT RAW (170 to 143) and made CON WRCH to the screen 10%
  faster, its own saving gone (`screenspeed` tests A, K and L, in simulation).
- **Related:** TXT OUTPUT RAW, TXT DRAW CHAR, CON WRCH, TXT SET CURSOR.

#### TXT CLEAR (0x0821)
Clear the screen.
- **Action:** clears the whole frame (text and graphics) and puts the cursor at the top left.
- **Registers:** changes r1-r7 and the flags; keeps the rest.

#### TXT DRAW CHAR (0x0822)
Draw a character anywhere.
- **Entry:** r1 the character (0-255; control codes are drawn as their glyphs), r2 the column
  (taken mod 64), r3 the row (mod 32).
- **Exit:** the cursor is not moved.
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Related:** TXT OUTPUT.

#### TXT SCROLL (0x0823)
Scroll the screen up a line.
- **Action:** moves the frame up 8 pixel rows and clears the bottom text line. The cursor stays.
- **Registers:** changes r1-r7 and the flags; keeps the rest.

#### TXT SET CURSOR (0x0824)
Move the cursor.
- **Entry:** r1 the column (0-63), r2 the row (0-31); taken mod 64 and mod 32.
- **Registers:** changes r1-r2, r7 and the flags; keeps the rest.
- **Related:** TXT GET CURSOR.

#### TXT GET CURSOR (0x0825)
Ask where the cursor is.
- **Exit:** r1 the column (64 if the line has just been filled), r2 the row.
- **Registers:** changes r1-r2 and the flags; keeps the rest.

#### TXT CUR ON (0x0826)
Show the cursor (its cell inverted, blinking).
- **Registers:** changes r1 and the flags; keeps the rest.
- **Related:** TXT CUR OFF.

#### TXT CUR OFF (0x0827)
Hide the cursor.
- **Registers:** changes r1 and the flags; keeps the rest.

#### TXT SET COLOURS (0x0828)
Set the display's colours.
- **Entry:** r1 the foreground, r2 the background, r3 the border, each 0-7: 4 red + 2 green + 1
  blue (so 7 white, 0 black).
- **Registers:** changes r1-r4 and the flags; keeps the rest.
- **Notes:** the frame has one bit a pixel, so these colour the whole screen: set pixels in the
  foreground, clear ones in the background.
- **Related:** TXT GET COLOURS.

#### TXT GET COLOURS (0x0829)
- **Exit:** r1 the foreground, r2 the background, r3 the border.
- **Registers:** changes r1-r4 and the flags; keeps the rest.

#### TXT OUTPUT RAW (0x082A)
TXT OUTPUT's work without its saving of the registers (09/12/2026): for callers that keep nothing in
r1-r7 across a call anyway, as compiled BCPL doesn't (BCPL's `SCREEN:` stream uses it).
- **Entry:** r1 the character, as TXT OUTPUT.
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Related:** TXT OUTPUT.

#### TXT SET MATRIX (0x082B)
Define a character's shape (14/12/2026), as BASIC's `VDU 23`.
- **Entry:** r1 the character (0-255), r2 its rows 0-3, r3 its rows 4-7: a byte a row, the first row
  in the top byte, the leftmost pixel in each byte's top bit (the font's form, section 2).
- **Exit:** C set; C clear, r1 0, for r1 above 255.
- **Registers:** changes r1, r4 and the flags; keeps the rest.
- **Notes:** the font is in the tables' RAM, which is write protected (section 2): this call clears
  the protection for its two stores, with interrupts off, and puts it back as it was. Characters
  already on the screen keep their old shape. The next reset or `g` restores the font.
- **Related:** TXT GET MATRIX.

#### TXT GET MATRIX (0x082C)
- **Entry:** r1 the character (0-255).
- **Exit:** r1 its rows 0-3, r2 its rows 4-7, C set; C clear, r1 0, for r1 above 255.
- **Registers:** changes r1, r2 and the flags; keeps the rest.
- **Related:** TXT SET MATRIX.

#### TXT SET INVERSE (0x082D)
Whether text is inverse (16/12/2026): BASIC's `COLOUR 129` and the other background colours.
- **Entry:** r1 0 for normal text, anything else for inverse.
- **Registers:** changes r1 and the flags; keeps the rest.
- **Notes:** while it is on, every character is drawn inverse (TXT OUTPUT's, TXT DRAW CHAR's), and TXT
  CLEAR and scrolling fill with set pixels. What is on the screen already stays as it is. SCR SET MODE,
  a reset and `g` turn it off, and the CLI puts it back as it was when a program ends.
- **Related:** TXT SET COLOURS (the whole screen's two colours).

#### TXT SET PEN (0x082E), TXT SET PAPER (0x082F)
The ink text is drawn in, and the ink of its background (21/12/2026).
- **Entry:** r1 the ink (0-15; the low bits are used in modes with fewer).
- **Registers:** changes r1 and the flags; keeps the rest.
- **Notes:** the colour display's: characters are drawn in the pen on the paper, and TXT CLEAR and
  scrolling fill with the paper; TXT SET INVERSE swaps them. SCR SET MODE, a reset and `g` make the
  pen white (ink 1, 3 or 7 in modes of 2, 4 or 16 colours) and the paper ink 0. The Tang Nano's
  display keeps them but doesn't use them: TXT SET COLOURS and TXT SET INVERSE are its way.

#### TXT GET PEN (0x0830)
- **Exit:** r1 the pen, r2 the paper.
- **Registers:** changes r1, r2 and the flags; keeps the rest.

### GRA: graphics (pack 2, 0x0840)

Coordinates are pixels, (0, 0) at the top left, x to the right (0-511), y down (0-255). Points
off the frame are left out, so lines and shapes are clipped. The **mode** given to the drawing
calls says what happens to each pixel: 0 clear it, 2 invert it, 4 use the pen (GRA SET PEN), 5
nothing, any other value set it (so BCPL's TRUE, -1, sets).

#### GRA PLOT (0x0840)
Plot a point.
- **Entry:** r1 x, r2 y, r3 the mode.
- **Registers:** changes r1-r5, r7 and the flags; keeps the rest.
- **Related:** GRA TEST, GRA LINE.

#### GRA TEST (0x0841)
Read a pixel.
- **Entry:** r1 x, r2 y.
- **Exit:** r1 1 if the pixel is set, 0 if clear or off the frame.
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Notes:** BASIC's `POINT`.

#### GRA LINE (0x0842)
Draw a line.
- **Entry:** r1 x0, r2 y0, r3 x1, r4 y1, r5 the mode.
- **Action:** every point from (x0, y0) to (x1, y1), both ends included (Bresenham's algorithm).
- **Registers:** changes r1-r4, r6-r7 and the flags; keeps the rest.

#### GRA FILL RECT (0x0843)
Fill a rectangle.
- **Entry:** r1 x, r2 y (the top left), r3 width, r4 height, r5 the mode.
- **Registers:** changes r2-r4, r6-r7 and the flags; keeps the rest.
- **Notes:** nothing if the width or height is less than 1.

#### GRA FILL TRIANGLE (0x0844)
Fill a triangle.
- **Entry:** r1 the address of six words: x0, y0, x1, y1, x2, y2; r2 the mode.
- **Action:** the triangle's points, edges included (its edges walked as GRA LINE's, each row
  filled between them).
- **Registers:** changes r1, r3-r7 and the flags; keeps the rest.
- **Notes:** uses 512 words of stack below r14.

#### GRA SET PEN (0x0845)
Set the pen used by mode 4.
- **Entry:** r1 the colour, r2 the action, as BBC BASIC's `GCOL action, colour`: 0 store, 1 OR,
  2 AND, 3 EOR, 4 invert, any other leave the pixel.
- **Action:** with one bit a pixel, works out what mode 4 does: the colour's bit 0 is the pixel
  (as in the BBC Micro's two-colour modes), so the pen sets, clears, inverts or leaves a pixel.
- **Registers:** changes r1, r3 and the flags; keeps the rest.
- **Notes:** the pen is colour 1, action 0 (it sets) at reset, at `g` and after SCR SET MODE; with the
  colour display it is white (ink 1, 3 or 7) after SCR SET MODE. On the colour display GRA PLOT's
  modes are 0 ink 0, 2 every bit of the ink inverted, 4 the pen, 5 nothing, others ink 1; GRA TEST
  gives the pixel's ink.

#### GRA GET PEN (0x0846)
- **Exit:** r1 the colour, r2 the action.
- **Registers:** changes r1-r2 and the flags; keeps the rest.

### SCR: the display (pack 3, 0x0860)

#### SCR PRESENT (0x0860)
Ask whether there is a display.
- **Exit:** r1 1 and C set if there is one, else r1 0, C clear.
- **Registers:** changes r1 and the flags; keeps the rest.
- **Notes:** found at reset and at each `g`.

#### SCR ON (0x0861), SCR OFF (0x0862)
Turn the picture on or off (the frame's contents are kept).
- **Registers:** changes r1 and the flags; keeps the rest.

#### SCR WAIT FLYBACK (0x0863)
Wait for the frame flyback.
- **Action:** waits until the next vertical blanking starts (at once without a display), as the
  CPC's MC WAIT FLYBACK: for changing the screen without tearing.
- **Registers:** changes r1 and the flags; keeps the rest.

#### SCR SET MODE (0x0864)
Set the screen mode.
- **Entry:** r1 the mode.
- **Exit:** C set, r1 1: the screen is cleared, the cursor home and the pen reset. A mode this
  build doesn't have: C clear, r1 0, nothing done.
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Notes:** the Tang Nano build has mode 0 only (512 x 256, one bit a pixel). The ULX3S's colour
  display (21/12/2026, `doc/colour.md`) has modes 0-7: 0 512 x 256 in 2 colours, 1 512 x 256 in 16,
  2 320 x 256 in 4, 3 320 x 256 in 16, 4 160 x 256 in 16, 5 640 x 400 in 2, 6 640 x 400 in 4, 7
  640 x 200 in 16. Text is 8 x 8 pixels. A mode sets the BBC's colours for its depth (black and
  white; black, red, yellow, white; the eight colours, then the eight flashing), shows and draws
  screen 0, and makes text and the pen white on ink 0. Ask SCR MODE INFO rather than assume.

#### SCR GET MODE (0x0865)
- **Exit:** r1 the mode.
- **Registers:** changes r1 and the flags; keeps the rest.

#### SCR MODE INFO (0x0866)
Describe a mode.
- **Entry:** r1 the mode.
- **Exit:** C set, r1 the width, r2 the height (pixels), r3 the bits a pixel, r4 the screens it has room
  for (SCR SET SCREENS); a mode this build doesn't have: C clear, r1-r3 0.
- **Registers:** changes r1-r7 and the flags; keeps the rest.

#### SCR SET SCREENS (0x0867)
Choose the screen shown and the screen drawn, for double buffering (21/12/2026).
- **Entry:** r1 the screen shown, r2 the screen drawn (each from 0 to one fewer than SCR MODE INFO's r4).
- **Exit:** C set, r1 1; a screen the mode hasn't: C clear, r1 0, nothing done.
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Notes:** the colour display has room for 4 screens in mode 0, 3 in modes 2 and 4, 2 in mode 5,
  and 1 in the others; the Tang Nano's display 1. The screen shown changes at the next vertical
  blanking: call SCR WAIT FLYBACK before drawing in the one that was shown. Text scrolling moves
  every screen (but in mode 0), so a program that changes screens shouldn't scroll.

#### SCR GET SCREENS (0x0868)
- **Exit:** r1 the screen shown, r2 the screen drawn, r3 how many the mode has.
- **Registers:** changes r1-r7 and the flags; keeps the rest.

#### SCR SET INK (0x0869)
Set an ink's colours (21/12/2026), as the CPC's SCR SET INK.
- **Entry:** r1 the ink (0-15), r2 its first colour and r3 its second, each 0xRGB (4 bits each).
- **Exit:** C set and r1 1; an ink the display hasn't: C clear, r1 0.
- **Registers:** changes r1, r4-r7 and the flags; keeps the rest.
- **Notes:** an ink with two colours flashes between them (SCR SET FLASHING); give the same twice
  for a steady one. The Tang Nano's display has inks 0 and 1, its background and foreground (TXT SET
  COLOURS), each colour's top bits; the second colour is ignored.

#### SCR GET INK (0x086A)
Read an ink's colours (21/12/2026).
- **Entry:** r1 the ink (0-15).
- **Exit:** C set, r1 its first colour and r2 its second (0xRGB); an ink the display hasn't: C clear,
  r1 0.
- **Registers:** changes r1-r2, r4-r6 and the flags; keeps the rest.

#### SCR SET BORDER (0x086B)
- **Entry:** r1 the border's colour, 0xRGB (the Tang Nano's display: each colour's top bit).
- **Registers:** changes r1, r4-r6 and the flags; keeps the rest.

#### SCR SET FLASHING (0x086C)
- **Entry:** r1, r2: the frames (1-255) each of a flashing ink's two colours is shown; 25 and 25 at reset.
- **Registers:** changes r1, r2 and the flags; keeps the rest.
- **Notes:** the colour display's; the Tang Nano's display hasn't flashing inks.

### KM: the keyboard (pack 4, 0x0880)

The PS/2 keyboard is read under interrupt into a 16-character buffer; these calls read the
buffer. Characters are ASCII (UK layout), with Shift and Caps Lock, and Ctrl making 0x40-0x7F into
0x00-0x1F. Backspace 8, Tab 9, Enter 13, Esc 27; the keys without ASCII: 0x80 up,
0x81 down, 0x82 left, 0x83 right, 0x84 Home, 0x85 End, 0x86 Page Up, 0x87 Page Down, 0x88 Insert,
0x89 Delete (10/12/2026; it was 127, DEL, which serial terminals send for Backspace), 0x91-0x9C F1-F12. A full buffer drops keys.

#### KM READ CHAR (0x0880)
Take a character if there is one.
- **Exit:** C set and r1 the character; none waiting: C clear, r1 -1.
- **Registers:** changes r1-r2 and the flags; keeps the rest.
- **Notes:** doesn't wait.
- **Related:** KM WAIT CHAR, CON READ CHAR.

#### KM WAIT CHAR (0x0881)
Wait for a character.
- **Exit:** r1 the character.
- **Registers:** changes r1-r2 and the flags; keeps the rest.

#### KM TEST ESCAPE (0x0882)
Ask whether Esc has been pressed.
- **Exit:** C set and r1 1 if Esc was pressed since the last call, else C clear, r1 0.
- **Registers:** changes r1-r2 and the flags; keeps the rest.
- **Notes:** clears the flag. Esc also goes into the buffer as 27. The keyboard's alone: CON TEST
  ESCAPE adds the UART's Esc, and BASIC polls that (22/12/2026). The CLI's `recv` polls this one, so
  that its bytes from the UART aren't taken.

#### KM GET SHIFT (0x0883)
Ask which modifiers are held.
- **Exit:** r1 bits: 1 Shift, 2 Ctrl, 4 Alt (either side), 8 Caps Lock (on).
- **Registers:** changes r1-r3 and the flags; keeps the rest.

#### KM FLUSH (0x0884)
Empty the buffer.
- **Registers:** changes r1 and the flags; keeps the rest.

#### KM TEST KEY (0x0885)
Whether a key is held down now (14/12/2026), for games: BASIC's `INKEY` with a negative number.
- **Entry:** r1 the key number, 0-255: the key's PS/2 scan code (set 2) for a plain key, 0x80 plus
  it for an extended key (one whose code follows E0: the arrows, Insert, Home, the right Ctrl...).
  So Z is 0x1A, Space 0x29, the left Shift 0x12, the right Shift 0x59, Right 0xF4, Left 0xEB,
  Up 0xF5, Down 0xF2. The numbers are the keys' places, whatever the layout prints on them.
- **Exit:** r1 1 if it is held, else 0; C set. Not a key number (above 255): r1 0, C clear.
- **Registers:** changes r1-r3 and the flags; keeps the rest.
- **Notes:** the keyboard's decoder keeps the keys held from their make and break codes (KM_KEYS);
  every key counts, modifiers included. A key's characters still go to the buffer, so a program
  that only scans keys should empty it now and then (KM FLUSH). The parallel keyboard, which sends
  no break codes, can't support this.

### SIO: the UART (pack 5, 0x08A0)

The serial port (115200 baud on the boards).

#### SIO READ CHAR (0x08A0)
- **Exit:** C set and r1 the byte received; none: C clear, r1 -1. Doesn't wait.
- **Registers:** changes r1 and the flags; keeps the rest.

#### SIO WAIT CHAR (0x08A1)
- **Exit:** r1 the next byte received, waiting for it.
- **Registers:** changes r1 and the flags; keeps the rest.

#### SIO WRITE CHAR (0x08A2)
- **Entry:** r1 the byte. Waits for room in the transmitter's FIFO.
- **Registers:** changes r2 and the flags; keeps the rest.

#### SIO TEST (0x08A3)
- **Exit:** r1 the status: bit 0 room to send, bit 1 a byte has come.
- **Registers:** changes r1 and the flags; keeps the rest.

#### SIO FLUSH (0x08A4)
Empty both FIFOs (bytes not yet sent are lost).
- **Registers:** only the flags change; every register is kept.

### CON: the console (pack 6, 0x08C0)

The console joins the screen, the keyboard and the UART. BCPL's `wrch` and `rdch` are these
calls, so do BASIC's `PRINT` and `INPUT`.

#### CON WRCH (0x08C0)
Write a character to the console.
- **Entry:** r1 the character.
- **Action:** to the outputs set by CON SET OUTPUT: SIO WRITE CHAR and/or TXT OUTPUT, through
  their slots (so redirecting either redirects the console).
- **Exit:** r1 kept.
- **Registers:** changes r2 and the flags; keeps the rest.

#### CON RDCH (0x08C1)
Wait for a character from the console.
- **Exit:** r1 the character (CON READ CHAR's, waiting for one).
- **Registers:** changes r1-r2 and the flags; keeps the rest.

#### CON READ CHAR (0x08C2)
Take a character from the console if there is one.
- **Exit:** C set and r1 the character: the keyboard's (KM READ CHAR) first, else the UART's
  (SIO READ CHAR); none: C clear, r1 -1.
- **Registers:** changes r1-r2 and the flags; keeps the rest.

#### CON SET OUTPUT (0x08C3)
Choose the console's outputs.
- **Entry:** r1 bits: 1 the UART, 2 the screen (3 both).
- **Exit:** r1 the old bits.
- **Registers:** changes r1-r2 and the flags; keeps the rest.
- **Notes:** the UART and, with a display, the screen, at reset and at each `g` and so for the CLI
  booted from the card (22/12/2026: the UART alone at `g` before, so a program sent by the loader
  printed nothing on the screen). The CLI restores them after each program it runs.

#### CON TEST ESCAPE (0x08C4)
Ask whether Esc has come to the console, from the keyboard or the UART (22/12/2026).
- **Exit:** C set and r1 1 if Esc came since the last call, else C clear, r1 0.
- **Action:** the UART has no interrupt, so the bytes waiting in its FIFO are taken into the
  keyboard's buffer first, while that has room: CON READ CHAR reads it first, so they stay in order,
  and the rest wait in the FIFO. An Esc among them sets the keyboard's Escape flag, as the key does.
  Then KM TEST ESCAPE: the flag, read and cleared.
- **Registers:** changes r1-r2 and the flags; keeps the rest.
- **Notes:** BASIC polls this while a program runs, so Esc from a terminal on the UART stops it as
  the keyboard's does. A serial terminal's cursor keys send Esc sequences, which also count. A
  program that reads the UART itself (the CLI's `recv`) should use KM TEST ESCAPE, which leaves the
  UART alone.

### IO: input and output (pack 7, 0x08E0)

For languages without `in` and `out` (BCPL). Port numbers are in [jumpblock.md](jumpblock.md) and
`system/firmware/opc7sys_defs.s`.

#### IO IN (0x08E0)
- **Entry:** r1 the port. **Exit:** r1 its value.
- **Registers:** changes r1 and the flags; keeps the rest.

#### IO OUT (0x08E1)
- **Entry:** r1 the port, r2 the value.
- **Registers:** only the flags change; every register is kept.

#### IO IN BLOCK (0x08E2)
- **Entry:** r1 the first port, r2 an address, r3 n.
- **Action:** reads n consecutive ports, from r1 on, into n words from r2.
- **Registers:** changes r1-r3, r5 and the flags; keeps the rest.

#### IO OUT BLOCK (0x08E3)
- **Entry:** r1 the first port, r2 an address, r3 n.
- **Action:** writes n words from r2 to n consecutive ports, from r1 on.
- **Registers:** changes r1-r3, r5 and the flags; keeps the rest.

#### IO FILL (0x08E4)
- **Entry:** r1 the first port, r2 the value, r3 n.
- **Action:** writes the value to n consecutive ports (the frame memory's words, for instance).
- **Registers:** changes r1, r3-r4 and the flags; keeps the rest.

### SD: the SD card (pack 8, 0x0900)

The card in the board's TF slot, in SPI mode, by 512-byte blocks. Files are the job of `fat.b`
(BCPL; [storage.md](storage.md)), not the ROM. The card's state is kept at `g`, so it needs
starting once after reset.

#### SD INIT (0x0900)
Start the card.
- **Exit:** C set and r1 the state (as SD STATUS); no card, or it failed: C clear, r1 0, r2 where
  it failed: step * 256 + the byte that was wrong (steps 1 CMD0, 2 CMD8, 3 ACMD41, 4 CMD58, 5
  CMD16).
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Notes:** can take up to about 2 seconds.

#### SD READ BLOCK (0x0901)
Read a block.
- **Entry:** r1 the block number, r2 the address of 128 words.
- **Exit:** C set, r1 1: the block's 512 bytes are there, four to a word with byte 0 in bits 7-0
  (BCPL's `buf%i` is byte i). Failed: C clear, r1 0, r2 the error: 0 the card not started,
  0x1nn the command's response, 0x2nn an error token, 0x300 no data in time.
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Notes:** takes a block number for every kind of card (SDSC cards' byte addresses are made
  from it).

#### SD STATUS (0x0902)
- **Exit:** r1 the state: 0 not started, else bit 0 ready, bit 1 SDHC/SDXC, bit 2 a version 2
  card.
- **Registers:** changes r1 and the flags; keeps the rest.

#### SD WRITE BLOCK (0x0903)
Write a block.
- **Entry:** r1 the block number, r2 the address of 128 words (in SD READ BLOCK's order).
- **Exit:** C set, r1 1 once the card has finished writing; failed: C clear, r1 0, r2 the error:
  0 the card not started, 0x1nn the command's response, 0x2nn the data response, 0x300 still
  busy after about half a second.
- **Registers:** changes r1-r7 and the flags; keeps the rest.
- **Notes:** this writes the card directly: writing a block a filesystem uses corrupts it.

## 5. The slots at a glance

| Slot | Call | | Slot | Call |
|---|---|---|---|---|
| 0x0800 | KL VERSION | | 0x0863 | SCR WAIT FLYBACK |
| 0x0801 | KL TIME PLEASE | | 0x0864 | SCR SET MODE |
| 0x0802 | KL TIME SET | | 0x0865 | SCR GET MODE |
| 0x0803 | KL DELAY | | 0x0866 | SCR MODE INFO |
| 0x0804 | KL CYCLES | | 0x0867 | SCR SET SCREENS |
| 0x0805 | KL CLOCK | | 0x0868 | SCR GET SCREENS |
| 0x0806 | KL FLUSH CACHES | | 0x0869 | SCR SET INK |
| 0x0807 | KL SET VECTOR | | 0x086A | SCR GET INK |
| 0x0808 | KL SET INTERRUPT | | 0x086B | SCR SET BORDER |
| 0x0820 | TXT OUTPUT | | 0x086C | SCR SET FLASHING |
| 0x0821 | TXT CLEAR | | 0x0880 | KM READ CHAR |
| 0x0822 | TXT DRAW CHAR | | 0x0881 | KM WAIT CHAR |
| 0x0823 | TXT SCROLL | | 0x0882 | KM TEST ESCAPE |
| 0x0824 | TXT SET CURSOR | | 0x0883 | KM GET SHIFT |
| 0x0825 | TXT GET CURSOR | | 0x0884 | KM FLUSH |
| 0x0826 | TXT CUR ON | | 0x0885 | KM TEST KEY |
| 0x0827 | TXT CUR OFF | | 0x08A0 | SIO READ CHAR |
| 0x0828 | TXT SET COLOURS | | 0x08A1 | SIO WAIT CHAR |
| 0x0829 | TXT GET COLOURS | | 0x08A2 | SIO WRITE CHAR |
| 0x082A | TXT OUTPUT RAW | | 0x08A3 | SIO TEST |
| 0x082B | TXT SET MATRIX | | 0x08A4 | SIO FLUSH |
| 0x082C | TXT GET MATRIX | | 0x08C0 | CON WRCH |
| 0x082D | TXT SET INVERSE | | 0x08C1 | CON RDCH |
| 0x082E | TXT SET PEN | | 0x08C2 | CON READ CHAR |
| 0x082F | TXT SET PAPER | | 0x08C3 | CON SET OUTPUT |
| 0x0830 | TXT GET PEN | | 0x08C4 | CON TEST ESCAPE |
| 0x0840 | GRA PLOT | | 0x08E0 | IO IN |
| 0x0841 | GRA TEST | | 0x08E1 | IO OUT |
| 0x0842 | GRA LINE | | 0x08E2 | IO IN BLOCK |
| 0x0843 | GRA FILL RECT | | 0x08E3 | IO OUT BLOCK |
| 0x0844 | GRA FILL TRIANGLE | | 0x08E4 | IO FILL |
| 0x0845 | GRA SET PEN | | 0x0900 | SD INIT |
| 0x0846 | GRA GET PEN | | 0x0901 | SD READ BLOCK |
| 0x0860 | SCR PRESENT | | 0x0902 | SD STATUS |
| 0x0861 | SCR ON | | 0x0903 | SD WRITE BLOCK |
| 0x0862 | SCR OFF | | 0x09E0 | JB_BCPL (for BCPL) |

For BASIC, the same as variables (lower case, BASIC's hex):

```
kl_version=&800:kl_time_please=&801:kl_time_set=&802:kl_delay=&803:kl_cycles=&804
kl_clock=&805:kl_flush_caches=&806:kl_set_vector=&807:kl_set_interrupt=&808
txt_output=&820:txt_clear=&821:txt_draw_char=&822:txt_scroll=&823:txt_set_cursor=&824
txt_get_cursor=&825:txt_cur_on=&826:txt_cur_off=&827:txt_set_colours=&828:txt_get_colours=&829
txt_output_raw=&82A:txt_set_matrix=&82B:txt_get_matrix=&82C:txt_set_inverse=&82D
txt_set_pen=&82E:txt_set_paper=&82F:txt_get_pen=&830
gra_plot=&840:gra_test=&841:gra_line=&842:gra_fill_rect=&843:gra_fill_triangle=&844
gra_set_pen=&845:gra_get_pen=&846
scr_present=&860:scr_on=&861:scr_off=&862:scr_wait_flyback=&863:scr_set_mode=&864
scr_get_mode=&865:scr_mode_info=&866:scr_set_screens=&867:scr_get_screens=&868
scr_set_ink=&869:scr_get_ink=&86A:scr_set_border=&86B:scr_set_flashing=&86C
km_read_char=&880:km_wait_char=&881:km_test_escape=&882:km_get_shift=&883:km_flush=&884
km_test_key=&885
sio_read_char=&8A0:sio_wait_char=&8A1:sio_write_char=&8A2:sio_test=&8A3:sio_flush=&8A4
con_wrch=&8C0:con_rdch=&8C1:con_read_char=&8C2:con_set_output=&8C3:con_test_escape=&8C4
io_in=&8E0:io_out=&8E1:io_in_block=&8E2:io_out_block=&8E3:io_fill=&8E4
sd_init=&900:sd_read_block=&901:sd_status=&902:sd_write_block=&903
```
