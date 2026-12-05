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
| 4 | Files: `SAVE`, `LOAD`, `CHAIN` (programs as plain text), `OPENIN`, `OPENOUT`, `BGET#`, `BPUT#`, `PRINT#`, `INPUT#`, `CLOSE#`; star commands | |
| 5 | Graphics and sound-free extras: `CLS`, `MOVE`, `DRAW`, `PLOT`, `POINT`, `GCOL`, `VDU`; `TIME`, `RND` | `CLS`, `TIME`, `RND` done |
| 6 | Real numbers: two words, about BBC BASIC's 40-bit precision; `SIN`, `COS`, `SQR`, `LOG`... | |

Left out for now: the inline assembler, and the `?` and `!` memory operators (memory is addressed by
word here: they need some thought). Possible later: BASIC V's `WHILE`, `CASE` and multi-line `IF`.

## How it works

**Memory.** BASIC takes nearly all of the heap as one block (`plat_memsize`). Addresses in BASIC
(`PAGE`, `TOP`, `LOMEM`, `HIMEM`) are byte addresses, a word address times 4, so `0%a` in BCPL is
the byte at `a`.

- The program from `PAGE` up. Each line is its number (high byte, low byte), its length in bytes,
  its text, and 13. A high byte of #xFF ends the program, as on the BBC Micro.
- The variables from `LOMEM` (just above `TOP`) up, never freed; any change to the program clears
  them. A hash table of 64 chains; each entry is its next, kind, three value words and the name.
  `A%`-`Z%` and `@%` are fixed and kept, as on the BBC Micro.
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
search the program from the start each time (a cache can come later). Errors are a `longjump` to
the top level, which runs the `ON ERROR` statements, or reports the error and returns to the prompt.

**The platform.** `software/basicplat.h` has the few things that differ between the OPC7 system and
the native test build (`software/basictests/cint/basicplat.h`): memory size, time, Escape, the next
key, `CLS` and `TAB(x,y)`. Escape is tested every 256 lines and jumps back.

## Differences from BBC BASIC so far

- No real numbers yet. `/` gives an integer when the division is exact, else the error "No real
  numbers yet"; so do `RND(1)`, `^` with a negative power and numbers with a `.` or an exponent.
  Integer overflow wraps (BBC BASIC would change to a real).
- `QUIT` (as in Brandy) returns to the CLI.
- `PRINT` ends a line unless the last item is followed by `;` (as Brandy does; a trailing `,` pads
  to the next field, then ends the line).

## Tests

`software/basictests/`: each `prog.bas` is a program, each `session.txt` lines typed at the prompt.
`check.sh` builds BASIC natively (cintsys) and compares its output with Brandy's for each of them
(`ours-*.txt` use what Brandy lacks, and aren't compared). `check.sh stdin` writes
`software/basic.stdin`, all of the tests typed in turn, which `system/sysrun.sh basic` runs on the
simulated system and compares with `software/basic.expected` (CG=1 too).

Found on the way (05/12/2026): Brandy gives 0 for `1 DIV 0` (BBC BASIC: "Division by zero"), and it
mishandles `""` inside a quoted `DATA` item; the tests avoid both. The interpreter found a fault in
the system's own compiler: since leaf functions keep their return address in r13 (02/12/2026),
`longjump` (which rewrites its own frame's link) returned to its caller instead. A function that
takes a local's address is no longer made a leaf.
