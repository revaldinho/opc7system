# OPC7 BASIC (design and progress, 05/12/2026)

A BBC BASIC-like interpreter, written from scratch in BCPL (`software/basic.b`), run from the CLI as
`BASIC.BIN`, so that it has the memory from 0x20000 up. The CLI keeps the file management (renaming,
directories); BASIC is a language.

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
| 4 | Files: `SAVE`, `LOAD`, `CHAIN` (programs as plain text), `OPENIN`, `OPENOUT`, `BGET#`, `BPUT#`, `PRINT#`, `INPUT#`, `CLOSE#`, `EOF#`, `PTR#`, `EXT#`; `*CAT`, `*DELETE`, `OSCLI` | done 05/12/2026 (not `OPENUP`) |
| 5 | Graphics and sound-free extras: `CLS`, `MODE`, `MOVE`, `DRAW`, `PLOT`, `POINT`, `GCOL`, `CLG`, `VDU`; `TIME`, `RND` | done 05/12/2026 |
| 6 | Real numbers: two words, about BBC BASIC's 40-bit precision; `SIN`, `COS`, `SQR`, `LOG`... | |

Left out for now: the inline assembler, and the `?` and `!` memory operators (memory is addressed by
word here: they need some thought). Possible later: BASIC V's `WHILE`, `CASE` and multi-line `IF`.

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
`CLEAR`): a name's variable (`varref`), and where a false `IF` goes on (its `ELSE` or the line's
end). Text outside the program (the immediate line, `EVAL`'s) is never cached. Errors are a `longjump` to
the top level, which runs the `ON ERROR` statements, or reports the error and returns to the prompt.

**Files.** A file's name is the card's, from the CLI's current directory (from the root if it starts
with `/`; `..` works), or a stream's if it has a `:` (`UART:`, `SD:path`). The CLI passes its current
directory and the command's line in the system space (`CLI_CWD`, `CLI_LINE`, 0xFFF25-26), so
`basic prog` in the CLI starts BASIC and `CHAIN`s `prog`. Run by the loader, BASIC is in the root.
- `SAVE` writes the program as text, as `LIST` shows it but without the line numbers' padding;
  `LOAD` and `CHAIN` read such text (a line without a number follows the one before it). The files
  can be read with the CLI's `type`, and written with any editor.
- `OPENIN` and `OPENOUT` give a channel, 1 to 8 (`OPENIN` 0 if there is no such file). Each is a
  stream (`streams.b`) with BASIC's own count of its place, a byte read ahead for `EOF#`, and its
  name, so that `PTR#` can move back (by reading it again from the start) and, where the length isn't
  known (natively), `EXT#` can find it. `PRINT#` and `INPUT#` use BBC BASIC's format: a number is
  `&40` and its four bytes, high first; a string 0, its length and its characters, last first.
  `BPUT#c,string` writes the string and a newline (`;` after it: no newline), as BASIC V does.
- `*CAT` (or `*.`) lists a directory, `*DELETE` deletes a file; other star commands are "Bad
  command" (the CLI does the rest). `OSCLI` does the same with a string.
- Files are closed by `CLOSE#0` and when BASIC ends (`QUIT`, or the end of its input).

**Graphics.** BBC BASIC's coordinates, 0-1279 across and 0-1023 up, whatever the mode, are
scaled to the mode's pixels (512 x 256 in mode 0, so a circle in BBC units is a wide ellipse). The
drawing is the ROM's (`doc/jumpblock.md`: GRA PLOT, LINE, FILL RECT, FILL TRIANGLE, SET PEN; SCR SET
MODE, MODE INFO), so BCPL programs have the same.
- `MODE n`: a mode the build has (SCR MODE INFO; only 0 on the Tang Nano), else "Bad MODE". It
  clears the screen, and resets the colours, the pen and the origin.
- `GCOL a,c` (or `GCOL c`): c < 128 the foreground, else the background (c - 128); a BBC BASIC's
  action (0 store, 1 OR, 2 AND, 3 EOR, 4 invert). With one bit a pixel, a colour's bit 0 is the pixel.
- `PLOT k,x,y`: k & 4 absolute (else from the last point), k & 3 nothing (a move), the foreground,
  invert, the background. The shapes: k 0-31 lines (dotted ones solid; 8-15, "without the last point",
  draw it), 64-71 a point, 80-87 a triangle with the last two points, 96-103 a rectangle from the
  last point. Other shapes only move. `MOVE` is `PLOT 4`, `DRAW` `PLOT 5`.
- `POINT(x,y)`: the pixel's colour, -1 off the screen. `CLG`: the screen in the background colour.
- `VDU`: each item a byte (`;` after it: two, low first), to the codes here: characters are printed;
  12 `CLS`, 16 `CLG`, 18 `GCOL`, 19 the palette (logical 0 or 1, BBC physical colour 0-7, as the
  display's two colours), 22 `MODE`, 25 `PLOT`, 26 and 29 the origin, 30 home, 31 `TAB`. The others are
  taken with their parameters and ignored. `COLOUR` is accepted and ignored: text has one pair of
  colours (`VDU 19`).
- `software/basicdemos/shapes.bas` draws some of it.

**The platform.** `software/basicplat.h` has the few things that differ between the OPC7 system and
the native test build (`software/basictests/cint/basicplat.h`): memory size, time, Escape, the next
key, `CLS` and `TAB(x,y)`, the graphics (natively each call is written out, and `POINT` gives 0), and opening, measuring, deleting and listing files. Escape is tested every 256 lines and jumps back.

## Differences from BBC BASIC so far

- No real numbers yet. `/` gives an integer when the division is exact, else the error "No real
  numbers yet"; so do `RND(1)`, `^` with a negative power and numbers with a `.` or an exponent.
  Integer overflow wraps (BBC BASIC would change to a real).
- `QUIT` (as in Brandy) returns to the CLI.
- Files: no `OPENUP` yet (the card's files are written from their start, not changed in place), and
  `PTR#` of a file being written can't move. `BGET#` at the end gives `&FE`, then the error "Eof"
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
`build/` natively, on the card image in simulation), `ours-files.txt` their errors and star commands, `ours-graphics.txt` the graphics (the calls BASIC makes, natively; on the system, `POINT`'s answers). `check.sh` builds BASIC natively (cintsys) and compares its output with Brandy's for each of them
(`ours-*.txt` use what Brandy lacks, and aren't compared). `check.sh stdin` writes
`software/basic.stdin`, all of the tests typed in turn, which `system/sysrun.sh basic` runs on the
simulated system and compares with `software/basic.expected` (CG=1 too).

The CLI's test (`system/sysrun.sh cli`, `BOOT=1`) also runs BASIC from the card: in a directory it
saves a program there, and `basic name` runs it.

Found on the way (05/12/2026): Brandy gives 0 for `1 DIV 0` (BBC BASIC: "Division by zero"), and it
mishandles `""` inside a quoted `DATA` item; the tests avoid both. The interpreter found a fault in
the system's own compiler: since leaf functions keep their return address in r13 (02/12/2026),
`longjump` (which rewrites its own frame's link) returned to its caller instead. A function that
takes a local's address is no longer made a leaf. And `RUN` with no program ran what followed the
program's end marker (now it does nothing).
