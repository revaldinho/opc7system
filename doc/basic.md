# OPC7 BASIC (design and progress, 06/12/2026)

A BBC BASIC-like interpreter, written from scratch in BCPL (`software/basic.b`), run from the CLI as
`BASIC.BIN`, so that it has the memory from 0x20000 up. The CLI keeps the file management (renaming,
directories); BASIC is a language. For using it, see the reference guide, [basic-reference.md](basic-reference.md);
this is how it was made and works.

Decided (05/12/2026):
- **The language:** BBC BASIC's, not a tiny BASIC. Its keywords, token values, operator precedence,
  `PRINT` formatting and error numbers. The error messages are BBC BASIC II's.
- **Written from scratch.** We have no C compiler for OPC7, and the Z80 BBC BASIC is shaped by its
  8-bit machine. The open versions are references: R. T. Russell's (zlib licence) may be adapted
  with credit; Matrix Brandy's (GPL) is read, not copied.
- **Integers first, real numbers later.** Values carry a type (`etype`) from the start, so reals add
  a type rather than a redesign.
- **Brandy as the reference.** The tests run in Matrix Brandy (`sbrandy`) and in this BASIC, built
  natively by cintsys, and the outputs are compared.

## Phases

| Phase | | State |
|---|---|---|
| 1 | The editor (`LIST`, `RUN`, `NEW`, `OLD`, `DELETE`, `RENUMBER`, `AUTO`), integers and strings, `PRINT`, `INPUT`, `IF`, `FOR`, `REPEAT`, `GOTO`, `GOSUB`, `ON`, errors (`ON ERROR`, `ERR`, `ERL`, `REPORT`, `ERROR`) | done 05/12/2026 |
| 2 | Arrays (`DIM`), `DATA`, `READ`, `RESTORE`; the string functions | done 05/12/2026 |
| 3 | `DEF PROC`, `DEF FN`, parameters, `LOCAL`, recursion; `EVAL` | done 05/12/2026 |
| 4 | Files: `SAVE`, `LOAD`, `CHAIN` (programs as plain text; BBC tokenised too, 11/12/2026), `OPENIN`, `OPENOUT`, `BGET#`, `BPUT#`, `PRINT#`, `INPUT#`, `CLOSE#`, `EOF#`, `PTR#`, `EXT#`; `*CAT`, `*DELETE`, `*RENAME`, `*CDIR`, `OSCLI` | done 05/12/2026 (`OPENUP`, `*RENAME`, `*CDIR` 07/12/2026) |
| 5 | Graphics and sound-free extras: `CLS`, `MODE`, `MOVE`, `DRAW`, `PLOT`, `POINT`, `GCOL`, `CLG`, `VDU`; `TIME`, `RND` | done 05/12/2026 |
| 6 | Real numbers: two words, BBC BASIC's 32-bit mantissa; `SIN`, `COS`, `SQR`, `LOG`... | done 06/12/2026 |

Added 06/12/2026: `WIDTH n` (a new line after n printed characters, as on the BBC Micro; Brandy
ignores it; `WIDTH 0` none; not the echo of a typed line), `ADVAL` (0: no analogue inputs or buffers),
`SOUND` and `ENVELOPE` (no sound: the arguments are checked, then ignored), and `CALL` and `USR`:
machine code at a word address (a byte address until 09/12/2026), called as a jump block call
(`jumpblock.md`) whichever compiler built BASIC: `A%` to `G%` in r1 to r7 (08/12/2026; it was `A%`, `X%`,
`Y%` in r1-r3, as the 6502's; now as BBC BASIC for ARM, whose `A%` to `H%` go in R0 to R7, OPC7's r0 being
0), the result (`USR`) r1, return by `mov pc, r13`, keeping r8-r12 and r14. The instruction cache is flushed first, so code just stored
with `!` runs. `CALL`'s parameter list isn't supported. An `ON ERROR` handler now ends when BASIC
returns to the prompt (as Brandy). Tests: `sound.bas`, `onerror.txt` (against Brandy); `ours-width.txt`,
`ours-call.txt` (the system only: natively `CALL` just prints its address).

**Page mode** (13/12/2026), as the BBC Micro's: `VDU 14` on, `VDU 15` off, or Ctrl-O while a line is
typed (the line editor passes the control keys it doesn't use to the caller's function; Ctrl-N, the
BBC's, is the editor's Down). `scrch`, under `out`, counts the screen's rows since the keyboard was
last read (`key`, `inkey`, `rdline`), with the column so that a line wrapped by the ROM counts each
row (the ROM wraps lazily: a full row's next character, not a newline, starts the next row); at a
screenful less one it waits for a key. Test: `ours-pagemode.txt` (each wait takes a key from the
lines that follow, so a miscount shows as an error).

**Line editing** (10/12/2026): lines typed at the prompt, for `AUTO` and for `INPUT` are edited with
the CLI's line editor (`software/edit.h`; the keys are in [storage.md](storage.md), section 5): the
cursor moves along the line, typing inserts, and Up and Down (^P, ^N) bring back the last 8 lines
typed at the prompt or for `AUTO` (`INPUT`'s aren't kept). **`EDIT n`** lists line `n` into the next
prompt's line, to be edited and entered again (as Brandy's `EDIT n`; a new number makes a copy). Esc
is an Escape error, as on the BBC: at the prompt a new prompt, and it ends `AUTO` (until 10/12/2026
Esc at the prompt left BASIC). Test: `ours-edit.txt`.

`INPUT` takes `TAB(x)`, `TAB(x, y)`, `SPC n` and `'` among its prompts, as `PRINT` does (09/12/2026; the
Master 128's manual: `INPUT TAB(0, 3) A$`). Test: `ours-input.txt` (not compared with Brandy, which prints
no `?` and no echo when its input isn't a terminal). A `FN` or `PROC` name can't end in `$` (as in Acorn's
BASIC and Brandy): `DEF FNupper$(s$)` is a Mistake.

**The inline assembler** (06/12/2026): `[ ... ]` assembles OPC7 code, statements separated by `:` and
line ends, in `opc7asm.py`'s syntax: `[pred.]mnemonic dst, src, imm` (predicates `1 0 z nz c nc mi pl`;
registers `r0`-`r15`, `pc`, `psr`; the long forms `ljsr lmov lsto lld` also as `dst, imm20`), mnemonics
in lower case, operands any BASIC expression. Each word is `pred<<28 | op<<24 | dst<<20 | src<<16 | imm`,
checked against `opc7asm.py` for every mnemonic and predicate. **`P%`, labels, `CALL` and `USR` take word addresses**
(the hardware's unit, as ARM BASIC uses the ARM's; decided 06/12/2026, `CALL` and `USR` 09/12/2026):
`P%=code% DIV 4` after `DIM code% n`, then `CALL start`, `USR(sum)` or `CALL code% DIV 4`. `DIM`'s
space, the variables and `PAGE`, `TOP`, `LOMEM` and `HIMEM` are byte addresses, always a word's. A
`CALL` or `USR` address must be below the top of BASIC's memory, or it is "Bad address": a byte
address given by mistake (`CALL code%`) is past it (BASIC's memory starts above word &40000, a
quarter of the 1M-word space). A BBC Micro program's call of the MOS (`CALL &FFF1`, OSWORD; `&FFF4`,
OSBYTE; any entry from OSRDRM `&FFB9` to OSCLI `&FFF7`) is an error naming it, "OSWORD not supported",
and the rest of `&FF00`-`&FFFF` is "Bad address", rather than words of RAM run (09/12/2026). ClockSP5's
`CALL &FFF1` is never reached: its `Z%` has bit 0 set. `.label` sets a
variable to `P%`; `OPT n`: 1 lists (the word address, the words, the text), 2 reports errors (without
it an undefined name is `P%`, so forward labels work in a first pass, and ranges aren't checked), 4
stores the code at `O%` while assembling for `P%`; `[` starts with `OPT 3`. `EQUD a, b...`; `EQUS s`
(four characters a word, low byte first, the last padded with 0s); `\` or `;` comments. Differences
from `opc7asm.py`: a register where a value belongs (`add r1, r2, r3`) is an error, not the number 3;
a missing register is an error, not a warning. Code in SDRAM is above 0x7FFF: jump to it with the
20-bit forms (`lmov pc, label`, `ljsr`). Test: `ours-asm.txt` (the system: `USR` 55 and 5050, a
listing at &3000, the errors).

The native build (Cintcode, for the tests) can't reach more than 32K bytes within a section (calls,
and the section's global initialisation table), which BASIC's code now exceeds: `check.sh` runs
`cint/split.py`, which makes it two sections, every function and static a global (`basicglobals.h`;
the statics set by `nstatics()` at `start()`'s beginning). The OPC7 builds compile `basic.b` as it is. The `?` and `!` memory operators (06/12/2026) use byte
addresses, as `PAGE`, `TOP` and `DIM X% n` do; `!` is 4 bytes, low first, at any address.

**BASIC V's structures** (06/12/2026), as in Brandy and RISC OS: `WHILE cond ... ENDWHILE` (tested at the top;
a false start skips to the matching `ENDWHILE`, nesting counted); `CASE v OF` ending its line, then lines
starting `WHEN a, b...` (the first match runs, from after its values, with or without a `:`, or the next line, up to the next `WHEN`), an
optional `OTHERWISE`, and `ENDCASE` (numbers or strings; a mixed pair is "Type mismatch"); a multi-line
`IF cond THEN` ending its line, an optional line starting `ELSE`, and a line starting `ENDIF`. Single-line
`IF ... THEN ... ELSE` is unchanged. The new keywords are two bytes in a program, `&CF` (`tk_bv`) and 1-8 (BASIC II
has no free single bytes left for them); a program using them won't load on a BBC. Where a skipped block
ends is cached by its start, as `IF`'s `ELSE` is. Errors as Brandy's: 46 Not in a 'WHILE' loop, 47 Cannot
find 'ENDCASE', 48 'OF' missing, 49 Cannot find 'ENDWHILE' matching this 'WHILE' / Cannot find matching
'ENDIF' for this 'IF' or 'ELSE'. Tests: `basicv.bas`, `basicv2.bas` (against Brandy), `ours-basicv.txt`.
The native build makes every function a global (`cint/split.py`, below).

## How it works

**Memory.** BASIC takes nearly all of the heap as one block (`plat_memsize`). Addresses in BASIC
(`PAGE`, `TOP`, `LOMEM`, `HIMEM`) are byte addresses, a word address times 4.

- The program from `PAGE` up, packed, a byte a character or token (`0%a` in BCPL is the byte at
  `a`). Each line is its number (high byte, low byte), its length, its text, and 13. A high byte
  of #xFF ends the program, as on the BBC Micro. (For a while it was a word a character, as a byte
  fetch was a call; with `bext`, below, packed is nearly as fast.)
- The variables from `LOMEM` (just above `TOP`) up, never freed; any change to the program clears
  them. A hash table of 64 chains; each entry is its next, kind, three value words and the name.
  `A%`-`Z%` and `@%` are fixed and kept, as on the BBC Micro. The names in the entries (and in
  `nbuf`, `pbuf`) are a word a character, which makes them quick to compare.
- A string variable has its string and its room in words; a longer string gets new room.
- Arrays: the entry points at a block of the number of dimensions, each one's size, then the
  elements (1 word for `A%()`, 3 for `A()`, 2 for `A$()`).
- Temporary strings (expression values) come from a separate area, reset at each statement. A
  `FN` call moves its base up, so the caller's temporaries are kept.

**Tokens.** A typed line is tokenised: BBC BASIC's token values, abbreviations (`P.`), and
conditional keywords (a variable may be called `ENDX`, as `END` is not tokenised before a letter or
digit). Line numbers after `GOTO`, `GOSUB`, `THEN`, `ELSE` and `RESTORE` are stored as BBC BASIC's
three-byte token, so `RENUMBER` can find them. Programs list as on Brandy (`10PRINT`: the spaces
after the line number aren't kept).

**Running.** `execute()` runs statements from `ptr` until the immediate line or the program ends,
an `ENDPROC`, or a `FN`'s `=`. The `FOR`, `REPEAT` and `GOSUB` stacks are separate, as in BBC BASIC
II. `PROC` and `FN` run their bodies by calling `execute()` again (BCPL's own recursion), with the
parameters and `LOCAL`s saved on a stack of their own and restored at the end. `GOTO` and `GOSUB`
search the program from the start each time (a cache can come later). Expressions are one
precedence-climbing loop (`exprp`, the levels in `optab`). Two caches, keyed by the place in the
program's text and emptied whenever the variables are cleared (any change to the program, `RUN`,
`CLEAR`): a name's variable (`varref`), where a false `IF` goes on (its `ELSE` or the line's
end), and a `PROC` or `FN` call's `DEF` (`finddef`, 09/12/2026: the name was read and looked up at every
call; a loop of procedure calls 27% fewer instructions). Text outside the program (the immediate line, `EVAL`'s) is never cached;
an installed library's is (`incode`).

**BASIC V additions (30/12/2026).** `RETURN` parameters: `retparams` reads the `DEF`'s parameter list for the
ones marked, the call takes the caller's variable for each (`varref`, made if new), and after the body their values
are copied, the locals put back (`poplocals`), then stored into the caller's variables. `LOCAL a()` pushes the
array entry's block pointer as a local word (cleared, so `DIM` makes a new one; restored at the end; the new
block isn't freed, as variables never move). `a() = ...`: `doassign` sets `wholeok`, and `element` gives the array
(a 0 cell) when its subscripts are just `)`, so ordinary assignments pay two stores; `arrayassign` fills or copies.
`MID$`, `LEFT$`, `RIGHT$` as statements are `dosubassign`. `TIME$` (`timestr`, `settime`) is a day number (MJD)
and seconds, advanced by `plat_time()`; the conversions (`mjd`, `ymd`) are `datelib`'s. The first `TIME$` reads the
calendar clock (`plat_rtcget`: devices.b's `rtcget`, the ULX3S's MCP7940N), if there is one and it is set, and
`TIME$` reads it again when a minute has passed (`clkrd`; a read takes about a millisecond), so that BASIC's
count doesn't drift from it; `TIME$=` sets it too (`plat_rtcset`). If that fails (no clock, or a year it can't
keep) `clkrtc` is FALSE and BASIC keeps its own time, not reading the clock again (31/12/2026). The native build's stand-ins have no clock.

**Line continuation and `*ESC` (30/12/2026).** `joinlines`, after a load and at `RUN`, joins a line ending in
`\` (outside strings, `REM`, `DATA` and `[`...`]`) to a next line starting with `\`, so the interpreter never
sees them and pays nothing. `escoff` (`*ESC OFF`) skips `escchk`'s Escape and lets `key` give 27; the flag is
cleared by reading it, and `*ESC ON` and the prompt clear it too, so a 27 typed meanwhile isn't a late Escape.

**`ON TIME` (30/12/2026).** The places that end a statement and go on elsewhere (`nextline`, `dogoto`, `NEXT`,
`UNTIL`) call `stepchk`, not `escchk`; it looks at the Escape flag every 256th time as before, and, with `ON TIME`
set, at `TIME` every 16th (`stepmask`). When `ontnext` has passed it pushes a `GOSUB` frame and goes to the
handler's text; `ontsub`, that frame's level, keeps it from starting again until the `RETURN` that pops it,
which goes on with `LOOP` (the frame is a statement's start, not a `GOSUB`'s end). The assembler sets `ontsub`
beyond any level while it runs, as its `nextline` is no statement boundary. `ON TIME LOCAL` pushes `ontptr` and
`ontline` as local words.

**Libraries (`INSTALL`, 30/12/2026).** `doinstall` loads the file with `LOAD`'s code (`loadat`, all three formats) at a
page 64 words above the variables, with `installing` set so that `clearvars` and `donew` leave the running program
alone and an error puts `page` and `top` back; then moves the lines (and their end) to just below `HIMEM` and lowers
`HIMEM` past them. `finddef` searches the program and then each library (`libs`); the libraries lie from `liblo` to
`libtop`. The immediate line's buffer, which the loaders use, is kept and put back. `donew` drops the libraries and
gives `HIMEM` back if it is still where `INSTALL` left it.
 Errors are a `longjump` to
the top level, which runs the `ON ERROR` statements, or reports the error and returns to the prompt.

**Files.** A file's name is the card's, from the CLI's current directory (from the root if it starts
with `/`; `..` works), or a stream's if it has a `:` (`UART:`, `SD:path`). The CLI passes its current
directory and the command's line in the system space (`CLI_CWD`, `CLI_LINE`, 0xFFF25-26), so
`basic prog` in the CLI starts BASIC and `CHAIN`s `prog`. Run by the loader, BASIC is in the root.
- `SAVE` writes the program as text, as `LIST` shows it but without the line numbers' padding;
  `LOAD` and `CHAIN` read such text (a line without a number follows the one before it; lines may
  end with LF, CR or both, 11/12/2026). The files can be read with the CLI's `type`, and written
  with any editor.
- **Tokenised files** (11/12/2026). `LOAD` and `CHAIN` take either of BBC BASIC's formats, whatever
  the file's name: the BBC Micro's (Acorn's 6502 BASIC: 13, then each line's number high and low, its
  length and tokens, then 13 ...; &FF at the end) and R. T. Russell's (BBC BASIC for Z80 under CP/M,
  for Windows, the Agon Light: each line's length, number low and high, tokens, 13; a 0 length at
  the end, then anything, such as CP/M's padding). The file is read whole into the program's memory
  and tried as each: every line's length must lead to the next and to the end, else it is read
  again as text. Both have our tokens and lengths, so a line needs at most its first three bytes
  reordered. `SAVE` writes the BBC Micro's format to a name ending `.BBC` (`SAVE "PROG.BBC"`): the
  program in memory with a 13 before it, and the BBC's line number encoding after `GOTO`. Only `PTR`, `PAGE`, `TIME`, `LOMEM` and `HIMEM` at a
  statement's start (assigned) differ: &CF-&D3 in the BBC's, our &8F-&93 both ways; they are
  changed on the way in and out. A program using this BASIC's own keywords (`WHILE`, `CASE`,
  `ENDIF`, `EDIT`, `QUIT`...) can't be saved so: "Not BBC BASIC II at line n" (`ERL` n). A BBC
  program's 6502 or Z80 assembler, MOS calls and `?&FE..` hardware won't run here. Test:
  `ours-bbc.txt` (a round trip, the error, CR-ended text, a Z80-format file). All 26 example
  programs in `sial/extras` (`BBC-BASIC-examples`, from BBC BASIC for Z80 under CP/M, and `AgonLight`)
  load and list correctly (11/12/2026). Russell's later BASICs (16/12/2026): lines stored with number 0
  (none) are numbered, and their single-byte tokens, 1-16 and &C6-&CE, become our keywords or, where
  there is none, the word as text (`newtokens`; the program is moved up and made again at `PAGE`, as
  lines may grow). `WAIT`, `ON` and `OFF` (the cursor) and `*REFRESH` (nothing) came with them. Test:
  `ours-russell.txt`. `SWAP` followed (17/12/2026): strings and whole arrays change over by their
  pointers. Tests: `swap.bas` (against Brandy), `ours-swap.txt` (its errors). `fm` opens a `.BBC` with BASIC, as a `.BAS`.
- `OPENIN` and `OPENOUT` give a channel, 1 to 8 (`OPENIN` 0 if there is no such file). Each is a
  stream (`streams.b`) with BASIC's own count of its place, a byte read ahead for `EOF#`, and its
  name, so that `PTR#` can move back (by reading it again from the start) and, where the length isn't
  known (natively), `EXT#` can find it. `PRINT#` and `INPUT#` use BBC BASIC's format: a number is
  `&40` and its four bytes, high first; a string 0, its length and its characters, last first.
  `BPUT#c,string` writes the string and a newline (`;` after it: no newline), as BASIC V does.
- `*CAT` (or `*.`) lists a directory (with the dates and times written, 31/12/2026: `plat_catent`), `*DELETE` deletes a file or an empty directory, `*RENAME from to`
  renames a file or directory or moves it to another directory, and `*CDIR` makes a directory
  (07/12/2026); other star commands are "Bad command" (the CLI does the rest). A name in double quotes
  may have spaces, and names that aren't 8.3 are kept as long names. Failures give ADFS's errors: 214
  "File not found", 196 "File exists", 180 "Dir not empty", 204 "Bad name", 189 "Access violation",
  198 "Disc full", and 220 "Syntax" for a missing name. `OSCLI` does the same with a string.
- Files are closed by `CLOSE#0` and when BASIC ends (`QUIT`, or the end of its input).

**Real numbers (phase 6, 06/12/2026).** A real is two words: the mantissa, 32 bits with its top bit
set (BBC BASIC's precision), and the exponent and sign. A variable's three value words are its type
and the two; an array element of `A()` likewise. In an expression a real is the address of its two
words: a temporary (reset at each statement, like temporary strings) or a variable's own cells, so
reading a variable copies nothing; a procedure's real arguments are copied, as its parameters are
set one at a time.
- As in BBC BASIC, `+`, `-` and `*` of integers give a real when the result overflows; `/` and `^`
  always give a real; `DIV`, `MOD`, `AND` and the like truncate reals to integers, as does assigning
  to an integer variable (`A%=2.7` is 2); `INT` rounds down.
- Rounding is to nearest (half up). With the multiply/divide unit, `+`, `-`, `*`, `/`, `SQR` and integer
  to real are assembler routines on it (`system/firmware/opc7sys_real.s`, 21/12/2026): the 64-bit product
  and the 64/32 divide directly, and every shift by a variable distance a multiply by a power of two.
  BASIC looks for the unit when it starts; without it (`MDC=0`, the native build) it uses its own BCPL
  versions on 32-bit words (`raddsw`, `rmulsw`, `rdivsw`, `rintsw`, `fsqrsw`: the product from four 16-bit
  products, the quotient in 16-bit digits). The results are the same to the last bit, which
  `software/realtest.b` checks. The reals loop used to profile them takes about half the time.
- Numbers are read to 18 significant digits (in 64
  bits) and rounded once. The digits are gathered up to 9 at a time in a word and folded into the 64 bits
  with one multiply by a power of ten (`pdig`, `pfold`), and with the unit the 64 bits become a real in the
  ROM (`realnorm`, 23/12/2026): the same results, and a program heavy in constants and `VAL` ran 4.5% faster.
  `PRINT` and `STR$` follow `@%`: general (G), E or fixed, up to 9 digits.
- The functions reduce their argument, then sum a short series by Horner's rule with the
  coefficients as packed reals: `SIN` and `COS` from x less a multiple of pi/2 (in two parts, so the
  reduction is accurate), `EXP` from x less a multiple of ln 2, `LN` from the mantissa in [0.71,
  1.42), `ATN` reduced below tan 15 degrees; `TAN`, `ASN`, `ACS`, `LOG`, `DEG` and `RAD` from those.
  They are within one or two units of the last bit. `SQR` is exact, correctly rounded: the mantissa's
  integer square root (12/12/2026); with the unit, an 8-bit estimate from a table and two divides (Newton's
  method), then corrected by a multiply (21/12/2026).
- `PRINT#` writes a real as `&FF`, the mantissa (its sign in the top bit, low byte first) and the
  exponent + 128, as BBC BASIC does.
- `basicdemos/sphere.bas` (the program used to compare piTubeDirect and Beeb816 in BBC BASIC; with
  `MODE 0` for `MODE 4`) takes 0.52 s on the simulated system (54 MHz, CG).

**ClockSP5** (github.com/dp111/ClockSP5, GPL-3.0, kept outside this repository), the BBC BASIC
timing program, compares a BASIC with a 2 MHz BBC Model B. On the board (06/12/2026, CG): on
average 120 MHz-equivalent (60 times the BBC B); real loops 135-295, trig/log 166, integer loops
82-105, strings 106, procedure calls 84, `GOSUB` 54 (it searched the program each time; 162 with a cache of line numbers, average 131). With number literals read once (ncache) and the variable cache checked in factor: average 142 (procedure calls 84 -> 74: the instruction cache, as the code moved; 21 cs both ways with plain RAM). The
targets for speeding BASIC up come from it.

**Placement in the data cache (21/12/2026).** The data cache is direct mapped, so places a multiple of 4096
words apart (8192 on the ULX3S) push each other out of it. When BASIC grew by 300 words its stack came to lie on
its statics that way, and integer loops ran at half speed. `start()` now sets the stack 128 words after the
statics and the program's memory 768 words after them, modulo 4096 (8192 since 30/12/2026, below), whatever BASIC's size and address
(`deeper`, `plat_align`). ClockSP5 on the boards with this and the real arithmetic on the multiply/divide
unit: CG 211 on the Tang Nano and 179 on the ULX3S (SIAL 126 and 110).

*Modulo 8192 (30/12/2026):* the alignment was modulo 4096, the Tang Nano's data cache, but the ULX3S's is 8192
words. With the calendar clock (BASIC and the library a little larger) ClockSP5's Real FOR loop fell from 259.5 to
213.0 and its Variant FOR loop from 138.8 to 123.5 on the ULX3S with CG (the whole 180.2 to 175.5), which searching
`basic.order` again didn't change. `plat_align` and `deeper` now work modulo 8192 (a multiple of 4096, so right for
both): the loops 259.0 and 138.8, ClockSP5 on the ULX3S CG 182.4, the others level (Tang CG 220.7, SIAL 149.1;
ULX3S SIAL 119.4).

**Placement in the instruction cache (21/12/2026).** The Tang Nano's instruction cache has 4K words in two ways, so
of three lines a multiple of 2048 words apart that a loop needs, one is always being fetched again. BASIC's busy
routines were spread over 20K words, and which of them clashed was luck. `software/basic.order` lists 45 routines to
put first in memory, and `system/reorder.py` moves them there when BASIC is built (by either compiler), so
`basic.b` keeps its own order. It also keeps the SIAL build's statics at one place whatever the order. The list came
from a search on a model of both caches of both boards (`system/order/search.py`, which says how to do it again after
a large change). In simulation, on 24 short programs: the Tang Nano 1.10
times as fast with SIAL (0.96 to 1.55) and 1.05 with CG; the ULX3S, whose 8K caches already avoid most of this,
1.01. ClockSP5 on the boards: CG 220 on the Tang Nano and 182 on the ULX3S (SIAL 135 and 112). `ORDER=0
./sysrun.sh basic` builds without it.

*Routines added since a search (30/12/2026):* a new routine isn't in the list, so it lands among the rest wherever
the source puts it, and if it is busy it can clash with the listed ones: `ON TIME`'s `stepchk`, called at every
line and loop, cost CG 4% on both boards until the list was searched again. So the list now ends with `rest:` and
the other routines (search.py writes them), and `reorder.py` warns at every build of a routine in neither part,
or of a name under `rest:` that has gone. A busy one calls for a new search; a seldom-run one can simply be added
under `rest:`. On the ULX3S, simulation found the order worth at most 5% (8K caches), and none with 32K-word caches:
a second-level cache in its spare block RAM wouldn't pay for BASIC.

*Searched again (22/12/2026):* the colour display's `MODE` and `COLOUR` left ClockSP5 as it was on the Tang Nano (SIAL
134.6 to 134.0, CG 219.0 to 219.6), but `VDU 23,0` and `*FX 19` after them cost about 4% (SIAL 134.0 to 128.4, CG 219.6 to
209.7), nearly all in its Variant loops (CG's FOR 172 to 117, REPEAT 157 to 130), which run none of the new code: the
layout. `system/order/search.py` run again (trace, then search, 8 starts of 300 s) found an order of the same 45 routines
scoring 35.8 (the old 45.2; the worst program's fills on the Tang Nano with CG 42.8% of its cycles to 23.6%). In
simulation, the Tang Nano 1.020 times as fast with SIAL and 1.039 with CG (the Variant loops 1.16 and 1.36 with CG; the
worst 0.97), the ULX3S 1.005. ClockSP5 on the boards: the Tang Nano SIAL 130.7 to 136.2, CG 208.4 to 217.8; the ULX3S
SIAL 111.5 to 113.1, CG 182.5 to 183.1.

**Graphics.** BBC BASIC's coordinates, 0-1279 across and 0-1023 up, whatever the mode, are
scaled to the mode's pixels (512 x 256 in `MODE 8`, so a circle in BBC units is a wide ellipse). The
drawing is the ROM's (`doc/firmware.md`: GRA PLOT, LINE, FILL RECT, FILL TRIANGLE, SET PEN; SCR SET
MODE, MODE INFO, SET INK; TXT SET PEN, SET PAPER), so BCPL programs have the same.
- `MODE n` (and `VDU 22,n`; 22/12/2026, `doc/colour.md`): the BBC Micro's numbers, each the nearest of
  the display's modes with the BBC's number of colours:

  | `MODE` | pixels | colours | text | the ROM's mode |
  |---|---|---|---|---|
  | 0, 3 | 640 x 400 | 2 | 80 x 50 | 5 |
  | 1 | 320 x 256 | 4 | 40 x 32 | 2 |
  | 2 | 160 x 256 | 16 | 20 x 32 | 4 |
  | 4, 6, 7 | 320 x 256 | 2 | 40 x 32 | 2, two of its colours used |
  | 5 | 160 x 256 | 4 | 20 x 32 | 4, four of its colours used |
  | 8-15 | as the ROM's | | | 0-7 |

  `MODE 8` is 512 x 256 in 2 colours. BASIC starts in the CLI's mode (22/12/2026): `MODE 8` on the Tang Nano and
  loaded through the loader, 80 x 50 (ROM mode 5, as `MODE 13`) from the ULX3S's CLI. A shadow mode (128 up) is its
  number less 128. Any other mode, and any the build hasn't (all but `MODE 8` on the Tang Nano), is
  `MODE 8`, so programs for other machines still run. It clears the screen, shows the cursor, and
  resets the colours, the palette, the pen and the origin.
- `GCOL a,c` (or `GCOL c`): c < 128 the foreground, else the background (c - 128), each taken MOD
  the mode's colours, as on the BBC Micro; a BBC BASIC's action (0 store, 1 OR, 2 AND, 3 EOR, 4
  invert). In a mode with fewer colours than the display's (`MODE 4`, `5`...), the display's other
  inks repeat the mode's, so EOR and invert give the BBC's colours.
  `TINT t` after it (or after `COLOUR`), BBC BASIC for Windows' and the Agon's, is accepted and
  ignored (12/12/2026).
- `PLOT k,x,y`: k & 4 absolute (else from the last point), k & 3 nothing (a move), the foreground,
  invert, the background. The shapes: k 0-31 lines (dotted ones solid; 8-15, "without the last point",
  draw it), 64-71 a point, 80-87 a triangle with the last two points, 96-103 a rectangle from the
  last point; as the Master's and the BBC Micro's Graphics Extension ROM (11/12/2026), 144-151 a
  circle's outline and 152-159 a filled one (centred on the last point, through the point given),
  192-199 an ellipse's outline and 200-207 a filled one (centred on the point before last, the last
  point on it level with the centre, the point given its top, which slants it). Drawn row by row of
  pixels in BBC units, so a circle is round on the 4:3 screen. Tested with jgh's `Ellipse.BBC`
  (`sial/extras/BBC-BASIC-jgh`) in the video simulation. Other shapes only move. `MOVE` is `PLOT 4`, `DRAW` `PLOT 5`.
- `POINT(x,y)`: the pixel's logical colour, -1 off the screen. `CLG`: the screen in the background colour.
- `VDU`: each item a byte (`;` after it: two, low first), to the codes here: characters are printed;
  12 `CLS`, 16 `CLG`, 17 `COLOUR`, 18 `GCOL`, 19 the palette (below), 20 the default colours and palette, 22 `MODE`, 23,0,r,v the BBC Micro's 6845 register r (below), 23,1,n the text cursor (0 hides it, else shows it; 08/12/2026), 25
  `PLOT`, 26 and 29 the origin, 30 home, 31 `TAB`. The others are
  taken with their parameters and ignored.
- `VDU 5` (30/12/2026): `out` sends what is printed, `PRINT`'s and `VDU`'s, to `gchar` instead of the screen, until
  `VDU 4` or `MODE` (`vdu5`). A character's shape comes from the ROM (TXT GET MATRIX) and is drawn a run of set
  pixels at a time (GRA's rectangles, in the pen: `GCOL`'s colour and action) with its top left at the graphics
  cursor, which then moves 1280 / columns BBC units on. The control codes move the graphics cursor, and `TAB(x,y)` and
  `VDU 31` (`tabxy`) put it at the cell's top left. Programs such as an eight queens board place their pieces so.
- `VDU 23,0,r,v,0,0,0,0,0,0` (22/12/2026): as on the BBC Micro, registers 12 and 13 (the high six bits and the low
  eight) are the screen's start, for hardware scrolling and panning; the other registers are ignored. The start
  counts the BBC's character cells, a byte of a line (2 pixels in `MODE 2`, 4 in `MODE 1` and `5`, 8 in the
  two-colour modes) by 8 lines, from the BBC's screen address for the mode (`&3000` in `MODE 0`-`2`: `&600` in the
  registers; `&4000` in 3, `&5800` in 4 and 5, `&6000` in 6, `&7C00` in 7) and wraps within the BBC's screen size,
  so BBC programs that move the screen work as they are. `MODE 8`-`15` count cells from the frame's start. It is
  the colour display's start (port `&44`, with its fine scroll for steps under 8 pixels), taken at the next vertical
  blanking; `MODE` resets it, and the Tang Nano's display ignores it. Unlike the BBC's, the display doesn't wrap at
  the screen's end: below it is the next screen's memory (SCR SET SCREENS), which a program can clear first.
  `sial/extras/Examples/beachball-opc7.bas` (outside the repository) is the BBC demo with its writes to the 6845
  made `VDU 23,0`.
- `VDU 19,l,p,r,g,b` (22/12/2026): logical colour l as BBC physical colour p, 0-7 (1 red, 2 green, 4
  blue), or 8-15, flashing between p - 8 and its opposite; with p 16, as RISC OS and BBC BASIC for
  Windows, or 255, as the Agon, as r, g, b (0-255; the display has 16 levels of each); with p 24, as
  RISC OS, the border's colour. The Tang Nano's display has logical colours 0 and 1, the top bit of
  each of red, green and blue, and no flashing.
- `COLOUR c` and `VDU 17,c` (16/12/2026; 22/12/2026): the text's colour, or from 128 its background's,
  MOD the mode's colours. The Tang Nano's display has one pair of colours for everything, so there a
  background other than 128 makes text inverse (the ROM's TXT SET INVERSE), and foregrounds are
  ignored. `PRINT`'s control codes with parameters go through `VDU` (`out`), but not while saving. `COLOUR l,p` is
  `VDU 19,l,p,0,0,0` and `COLOUR l,r,g,b` is `VDU 19,l,16,r,g,b`, as in BBC BASIC for Windows and on
  the Agon (11/12/2026; the Agon's `fireworks` uses it).
- `software/basicdemos/shapes.bas` draws some of it. `system/colbasic.sh` (22/12/2026; `CG=1` too) types
  `software/colbasic.stdin` at BASIC on the colour display (`VIDEO=2`): every mode's pixel size and colours found by
  `POINT`, the actions where a mode has fewer colours than the display, the palette and the text's colours.

**The platform.** `software/basicplat.h` has the few things that differ between the OPC7 system and
the native test build (`software/basictests/cint/basicplat.h`): memory size, time, Escape, the next
key, `CLS` and `TAB(x,y)`, the graphics (natively each call is written out, and `POINT` gives 0), and opening, measuring, deleting and listing files. Escape is tested every 256 lines and jumps back.
Escape is the ROM's CON TEST ESCAPE (22/12/2026; KM TEST ESCAPE before, the keyboard's alone), so Esc from
the UART stops a program too; on an Escape found while running, the keys waiting are dropped
(`plat_flushkeys`, KM FLUSH), the Esc's own 27 among them, which the prompt read before as a second Escape.

## Differences from BBC BASIC so far

- Reals have a wider exponent range than BBC BASIC's (about 1E-300 to 1E300; BBC BASIC's ends near
  1.7E38), and `EXP` allows up to 89 as BBC BASIC does.
- Brandy uses 64-bit doubles, so it differs in the last of 9 digits at times, and in its formats:
  this BASIC follows BBC BASIC II (`0.05` prints as `5E-2`, exponents aren't padded, `STR$` uses 9
  digits unless `@%`'s top byte is set).
- `QUIT` (as in Brandy) returns to the CLI.
- `PAGE=` (11/12/2026) sets where the program is, as the BBC's: the one already at that address if
  there is one (each line's length leading to the next, ending in 13), else an empty one; the program
  that was at `PAGE` stays where it is, found again by setting `PAGE` back, so two programs can be
  kept, and a running program carries on. The address is rounded down to a word (the BBC rounds to
  256 bytes) and must be in BASIC's memory, else "Bad PAGE" (a BBC Micro's `&1900` isn't). The
  variables are left as they are. Test: `ours-page.txt`.
- `LOMEM=` moves the variables (and clears them), `HIMEM=` lowers the top of memory; `*FX` is
  accepted and does nothing, but `*FX 19`, which waits for the vertical blanking (SCR WAIT FLYBACK;
  22/12/2026).
- Files: `OPENUP` (07/12/2026) opens an existing file to read and write (0 if there is none): `PTR#`
  moves anywhere, past `EXT#` making the file longer with zeros (as Brandy; it stopped at `EXT#` until
  11/12/2026), `BPUT#` and `PRINT#` overwrite or extend, `EOF#` is `PTR#>=EXT#`. `OPENOUT` makes the
  file empty, then opens it the same way (11/12/2026), so that, as on the BBC, it can be read and
  `PTR#` moved: BBC BASIC's random access examples (`f-rand0`...) open a new file so. A stream
  (`UART:`...) from `OPENOUT` is written only. Tests `openup.bas` (against Brandy), `ours-ptrout.bas`
  (Brandy stops reading an `OPENOUT` file at its first byte). `BGET#` at the end gives `&FE`, then the error "Eof"
  (223), as BBC BASIC does (Brandy gives 0 first).
- `PRINT` ends a line unless the last item is followed by `;` (as Brandy does; a trailing `,` pads
  to the next field, then ends the line).

## Speed (05/12/2026)

Profiled in simulation (`sysrun.sh` with `SIMARGS=+pcsample=64`, then `pcprof.py`): at first the
byte fetches (`__gbyt4`) took 28% of the time, and reading characters and names most of the rest.
In centiseconds on the simulated system (54 MHz, no SDRAM), built by the system's compiler (`CG=1`):

| | Before | After |
|---|---|---|
| `FOR I%=1 TO 10000:A%=A%+I%:NEXT` | 78 | 17 |
| `FNfib(15)` (recursive) | 33 | 10 |
| Sieve to 2000 | 60 | 14 |

In order of gain: a word a character (program and names), precedence climbing in place of six
levels of functions, the name cache, the `IF` cache, and the space and name tests done inline.
The profile is now flat: the expression loop, `varref`, `factor` and `execute` 10-14% each.

On the board (81 MHz, SDRAM and caches; centiseconds), before and after, and by both compilers:

| | Before, SIAL | After, SIAL | After, CG |
|---|---|---|---|
| The `FOR` loop above | 133 | 30 | 18 |
| `FNfib(18)` | 215 | 92 | 62 |
| Sieve to 2000 | 94 | 29 | 16 |
| PCW benchmarks 1, 2, 3 (`basictests/PCW`) | | 2, 12, 18 | 2, 5, 9 |

(A BBC Micro took 80, 310 and 810 for PCW 1-3, an Acorn A3010 4, 15 and 37; but this BASIC keeps
whole numbers as integers, where they used floating point.) With the board's SDRAM and caches,
BASIC takes about 1.5 times the cycles it does with the simulation's plain RAM: its 74 KB of code
misses in the caches more than the earlier programs did.

The program text was then packed again (05/12/2026): OPC7's new `bext` and `bdep` instructions
(`opc/docs/opc7spec.md`, `doc/benchmarks.md`) make the compiler's `v%k` 7 cycles, from 20. In
simulation (CG, 54 MHz) the loop, `FNfib(15)` and the sieve take 18, 11 and 16 cs, packed, against
17, 10 and 14 a word a character (and 21, 14 and 18 packed without `bext`).

## Tests

`software/basictests/`: each `prog.bas` is a program, each `session.txt` lines typed at the prompt.
`caches.bas` and `rerun.txt` check the caches; `files.bas` and `saveload.txt` the files (written in
`build/` natively, on the card image in simulation), `ours-files.txt` their errors and star commands, `reals.bas` the real numbers (their functions checked against tolerances, since Brandy's doubles can differ in the last digit), `ours-reals.txt` what Brandy does differently (formats, `STR$`) and the errors, `ours-graphics.txt` the graphics (the calls BASIC makes, natively; on the system, `POINT`'s answers). `check.sh` builds BASIC natively (cintsys) and compares its output with Brandy's for each of them
(`ours-*.txt` use what Brandy lacks, and aren't compared). `check.sh stdin` writes
`software/basic.stdin`, all of the tests typed in turn, which `system/sysrun.sh basic` runs on the
simulated system and compares with `software/basic.expected` (CG=1 too).
`system/colbasic.sh` (CG=1 too) runs `software/colbasic.stdin` on the colour display (22/12/2026): the
modes and colours, which the native build (one mode) and the suite's run (no display) can't show.

The CLI's test (`system/sysrun.sh cli`, `BOOT=1`) also runs BASIC from the card: in a directory it
saves a program there, and `basic name` runs it.

Found on the way (05/12/2026): Brandy gives 0 for `1 DIV 0` (BBC BASIC: "Division by zero"), and it
mishandles `""` inside a quoted `DATA` item; the tests avoid both. The interpreter found a fault in
the system's own compiler: since leaf functions keep their return address in r13 (02/12/2026),
`longjump` (which rewrites its own frame's link) returned to its caller instead. A function that
takes a local's address is no longer made a leaf. And `RUN` with no program ran what followed the
program's end marker (now it does nothing).
