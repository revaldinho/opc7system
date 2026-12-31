# OPC7 BASIC: reference guide (12/12/2026; colours and modes 22/12/2026; libraries, BASIC V and Russell additions 30/12/2026)

OPC7 BASIC is a BBC BASIC II -like language with additions from later BBC BASICs, so that many programs
written for the BBC Micro, the Master, RISC OS, BBC BASIC for Windows, the Z80 under CP/M and the Agon Light run on it.
This is a reference for using it. How it works inside, why things are as they are, and the tests
are in [basic.md](basic.md).

Where a feature comes from, if not BBC BASIC II, is shown in the **From** column:

| Mark | Source |
|---|---|
| (blank) | BBC BASIC II, the BBC Micro's |
| M | the BBC Master (BASIC IV) or the BBC Micro's Graphics Extension ROM |
| V | BBC BASIC V, RISC OS's (and Matrix Brandy's) |
| R | R. T. Russell's BBC BASICs: for Windows, for the Z80, the Agon Light's |
| O | OPC7 BASIC's own |

Keywords are upper case only: `print` is a variable's name, not `PRINT`.

## 1. Starting and leaving

| | |
|---|---|
| `basic` | at the CLI: start BASIC with no program |
| `basic name` | at the CLI: start BASIC and `CHAIN` the program `name` |
| Enter on a `.BAS` or `.BBC` file | in `fm`, the file manager: the same |
| `QUIT` | back to the CLI (V) |

BASIC has the memory from 0x20000 up.

**Typing a line.** A line with a number is put in the program, replacing any line with that
number; a number alone deletes that line. A line without a number runs at once. Lines are edited
with the CLI's line editor: Left and Right move, typing inserts, Backspace and Delete delete, and
Up and Down bring back the last 8 lines typed. The keys, with their Ctrl equivalents, are in
[storage.md](storage.md), section 5. Esc stops a running program ("Escape"), from the keyboard or a
terminal on the UART (22/12/2026; a terminal's cursor keys send Esc too), and, at the prompt, starts a
new line. The keys typed ahead are dropped with it, as on the BBC Micro.

Abbreviations as on the BBC Micro work when typing: `P.` for `PRINT`, `L.` for `LIST` and the
like. They are stored as the full keyword.

**Page mode** stops long output, such as a `LIST`, scrolling past faster than it can be read, as on
the BBC Micro. Ctrl-O, pressed while typing a line, turns it on or off; in a program, `VDU 14` turns
it on and `VDU 15` off. In page mode BASIC waits for a key each time a screenful has gone by since
the keyboard was last read: on the Tang Nano's 32-row screen, after 32 lines and then after every 31
more, so the last line of one page is the first of the next. A long line counts as the rows it
wraps onto. Any key shows the next page, and Esc stops with "Escape". (On the BBC Micro the keys were
Ctrl-N and Ctrl-O, but here Ctrl-N is the line editor's Down.)

## 2. Commands

These are mostly typed at the prompt, but most can be used in a program too.

| Command | | From |
|---|---|---|
| `AUTO [start[,step]]` | number the lines typed, from `start` (10), by `step` (10); Esc ends it | |
| `CHAIN "name"` | `LOAD`, then `RUN` | |
| `CLEAR` | forget all variables (except `A%`-`Z%` and `@%`) | |
| `DELETE a,b` | delete lines `a` to `b` | |
| `EDIT n` | put line `n` into the next prompt's line, to edit and enter again; a new number makes a copy | V |
| `LIST [a][,b]` | list the program, or line `a`, or lines `a` to `b` (`LIST ,b`, `LIST a,`) | |
| `LOAD "name"` | load a program: text, or tokenised in the BBC Micro's or R. T. Russell's format (found from the contents; lines without numbers, as his later BASICs save them, are numbered; keywords this BASIC hasn't are loaded as plain words) | O (tokenised: R) |
| `NEW` | start a new program | |
| `OLD` | bring back the program after `NEW` | |
| `RENUMBER [start[,step]]` | number the lines from `start` (10) by `step` (10), and the `GOTO`s and the like with them | |
| `RUN` | clear the variables and run the program from its start | |
| `SAVE "name"` | save the program as text; to a name ending `.BBC`, tokenised in the BBC Micro's format | O |

`SAVE "x.BBC"` refuses a program that uses keywords BBC BASIC II hasn't (`WHILE`, `CASE`, `ENDIF`,
`EDIT`, `WAIT`, `SWAP`, `QUIT`...): "Not BBC BASIC II at line n".

Programs from R. T. Russell's later BASICs (for Windows, SDL, the console) load too (16/12/2026). Their
lines often have no numbers: each is given the number after the line before's, from 1 ("Bad line numbers" if
a numbered line then leaves no room). Keywords of theirs that this BASIC hasn't (`SYS`,
`MOUSE`, `CIRCLE`, `EXIT`...) load as plain words: the program lists as it was, but stops with an error when it
reaches one.

Their line continuation works (30/12/2026): a line ending in `\` whose next line starts with `\` is one
statement. The two are joined into one line (the second's number goes) when the program is loaded or run, so
`LIST` and `SAVE` then show them joined ("Line too long" past 255 bytes). `\` in strings, `REM`, `DATA` and
assembler (a comment there) is left alone.

**Star commands**, at the start of a statement (`*CAT`), or from a string with `OSCLI`:

| Command | |
|---|---|
| `*CAT [dir]`, `*. [dir]` | list a directory: names, sizes, the dates and times written (31/12/2026) |
| `*CDIR name` | make a directory |
| `*DELETE name` | delete a file or an empty directory |
| `*RENAME from to` | rename a file or directory, or move it to another directory |
| `*TIMER ms` | `ON TIME`'s period, 10 ms on (250 at first; centiseconds, so rounded down to 10 ms) (R) |
| `*ESC OFF`, `*ESC ON` | Esc is a key (`GET` gives 27) / an Escape again; back on at the `>` prompt (R) |
| `*FX 19` | wait for the start of the next vertical blanking (the frame's flyback), as on the BBC Micro |
| `*FX ...` (others), `*REFRESH` | accepted, do nothing |

A name with spaces goes in double quotes. Other star commands give "Bad command": the CLI does the
rest.

## 3. Numbers, strings and variables

**Numbers.** Integers are 32 bits. Reals have BBC BASIC's 32-bit mantissa, about 9 significant digits,
but a wider range: about 1E-300 to 1E300 (the BBC's ends near 1.7E38).
- `&1F` is hexadecimal; `%1011` is binary (V).
- `+`, `-` and `*` of integers give an integer, or a real if it would overflow.
- `/` and `^` always give a real.
- `DIV`, `MOD` and the logical operators work on integers, truncating reals.
- Assigning a real to an integer variable truncates it (`A%=2.7` makes 2).

**Strings** are up to 255 characters. In a string constant, `""` is one `"`.

**Variables.** A name starts with a letter or `_`, then letters, digits, `_` or `` ` ``. The type
comes from its last character:

| Name | Type |
|---|---|
| `count`, `X` | real |
| `count%`, `X%` | integer |
| `name$` | string |

`A%` to `Z%` and `@%` always exist, and keep their values through `RUN`, `CLEAR`, `NEW` and `LOAD`.
`@%` sets how `PRINT` shows numbers, as on the BBC Micro. `@lib$` is the folder for libraries, `/BBC/lib/`
(the card's, beside the BBC programs; as Russell's, for `INSTALL @lib$+"name"`). Other variables are created by assigning
to them: using one first gives "No such variable".

**Arrays.** `DIM A(10)`, `DIM B%(3,4)`, `DIM N$(20)`: each subscript from 0 to the size given, up to
10 dimensions. `DIM P% 100` (no brackets) reserves room for at least 101 bytes and sets `P%` to its
address, a word's.

**Memory.** `?a` is the byte at address `a`, and `!a` the 32-bit word (4 bytes, low first); both can be
assigned (`?a=65`, `!a=&12345678`) and take an offset (`a?3`, `a!4`). Addresses are byte addresses,
as `PAGE` and `DIM` give. The `$` and `|` indirection operators aren't supported.

## 4. Operators

From the lowest priority to the highest:

| Priority | Operators |
|---|---|
| 1 | `OR`, `EOR` |
| 2 | `AND` |
| 3 | `=`, `<>`, `<`, `>`, `<=`, `>=`; the shifts `<<`, `>>` (arithmetic), `>>>` (logical) (V) |
| 4 | `+`, `-` |
| 5 | `*`, `/`, `DIV`, `MOD` |
| 6 | `^` |

Before an operand: `-`, `+`, `NOT`, `?`, `!`. A comparison gives `TRUE` (-1) or `FALSE` (0). `+`
joins strings, and strings compare as their characters do.

## 5. Statements

| Statement | | From |
|---|---|---|
| `BPUT#c, n` | write byte `n` to channel `c` | |
| `BPUT#c, s$[;]` | write the string, then a newline unless `;` follows | V |
| `CALL a` | run machine code at word address `a` (see section 9) | O |
| `CASE v OF` ... `WHEN a,b:` ... `OTHERWISE` ... `ENDCASE` | choose by value; `CASE ... OF` ends its line, each `WHEN` and `OTHERWISE` starts one; the colon may be left out (R) | V |
| `CLG` | clear the graphics screen to the background colour | |
| `CLOSE#c` | close channel `c`; `CLOSE#0` closes all | |
| `CLS` | clear the screen | |
| `COLOUR l,p` / `COLOUR l,r,g,b` | set logical colour `l` to physical colour `p`, or to red, green and blue (0-255) | R |
| `COLOUR c` | the text's colour, or with `c` from 128 its background's (`CLS` and scrolling use it), each MOD the mode's colours. The Tang Nano's display has one pair of colours for everything: there a background other than 128 makes text inverse and `COLOUR 128` puts it back, and foregrounds are ignored | |
| `DATA a, b, ...` | values for `READ` | |
| `DEF FNname(params)` ... `=value` | define a function; it returns with `=` | |
| `DEF PROCname(params)` ... `ENDPROC` | define a procedure | |
| `DEF PROCname(RETURN v, ...)` | a parameter marked `RETURN` gives its final value back to the caller's variable (an array element too; made if it doesn't exist), in a `FN` as well (30/12/2026) | V |
| `DIM ...` | arrays, or bytes of memory (section 3) | |
| `DRAW x,y` | a line to `x,y` (`PLOT 5`) | |
| `END` | end the program | |
| `ENDPROC` | return from a procedure | |
| `ENVELOPE ...`, `SOUND ...` | accepted and ignored: there is no sound | |
| `ERROR n, s$` | raise error `n` with message `s$` | V |
| `FOR v = a TO b [STEP s]` ... `NEXT [v][,w]` | a counted loop; `NEXT v, w` (or `NEXT,`) ends two | |
| `GCOL [a,] c [TINT t]` | the graphics colour and action (section 7); `TINT` is ignored | (`TINT` R) |
| `GOSUB n` ... `RETURN` | call the subroutine at line `n` | |
| `GOTO n` | go to line `n` | |
| `IF c THEN ... ELSE ...` | on one line; `THEN` or `ELSE` may be a line number | |
| `IF c THEN` / `ELSE` / `ENDIF` | over several lines: `THEN` ends its line, `ELSE` and `ENDIF` start theirs | V |
| `INPUT [prompt] v, ...` | read values typed; prompts as `PRINT`'s, including `TAB(x,y)`, `SPC` and `'` | (`TAB` M) |
| `INPUT LINE [prompt] v$` | read a whole line, commas and spaces included | |
| `INPUT#c, v, ...` | read values `PRINT#` wrote | |
| `INSTALL name$` | load a library: its `DEF PROC`s and `DEF FN`s are found by calls after the program's. Any of `LOAD`'s formats; with no extension, `name.bbc` if `name` isn't there. Put just below `HIMEM`, which is lowered past it; one already installed (by name) isn't loaded again; up to 8. `NEW`, `LOAD` and `CHAIN` drop them. `@lib$` is the card's `/BBC/lib/` (30/12/2026) | R |
| `[LET] v = e` | assign | |
| `LOCAL v, ...` | make variables local to a `PROC` or `FN`; `LOCAL a()` an array, undimensioned until the `PROC`'s `DIM`, the caller's back at the end (its memory isn't freed) | (`a()` V) |
| `a() = v, w, ...` / `a() = v` / `a() = b()` | assign an array's elements in turn (row by row), set them all to one value, or copy an array of the same size and type (30/12/2026) | V |
| `MID$(a$, p[, n]) = s$`, `LEFT$(a$[, n]) = s$`, `RIGHT$(a$[, n]) = s$` | replace characters of `a$` in place with `s$`'s, as many as fit (and `n` at most); `a$`'s length stays (30/12/2026) | V |
| `MODE n` | change mode and clear the screen (section 7) | |
| `MOVE x,y` | move the graphics cursor (`PLOT 4`) | |
| `ON n GOTO a, b, ... [ELSE ...]` | go to the `n`th line number; `GOSUB` too | |
| `ON ERROR ...` / `ON ERROR OFF` | statements to run on an error / back to reporting errors | |
| `ON TIME ... : RETURN` / `ON TIME OFF` | statements to run every 250 ms (`*TIMER`), as a `GOSUB`, between statements: not during `GET`, `INPUT`, `WAIT` or the assembler, and not again until their `RETURN`; `ON TIME LOCAL` in a `PROC` or `FN`, the one before back at its end; off at `RUN` and at the prompt (30/12/2026) | R |
| `ON` / `OFF` | show / hide the text cursor | R |
| `WAIT n` / `WAIT` | wait `n` centiseconds / about a frame (2) | R |
| `OSCLI s$` | a star command from a string | |
| `PLOT k,x,y` | draw (section 7) | |
| `PRINT ...` | print (below) | |
| `PRINT#c, e, ...` | write numbers and strings to channel `c` | |
| `PROCname(args)` | call a procedure | |
| `READ v, ...` | read the next `DATA` values | |
| `REM ...` | a comment | |
| `REPEAT` ... `UNTIL c` | loop until `c` is true | |
| `REPORT` | print the last error's message | |
| `RESTORE [n]` | `READ` from the start, or from line `n` | |
| `STOP` | stop with the error "STOP" | |
| `SWAP a, b` | exchange two variables or array elements of the same type, or whole arrays (`SWAP a(), b()`); an integer and a real are converted | R |
| `TRACE ...` | accepted and ignored | |
| `VDU a, b; ...` | send bytes to the screen, a word (two bytes) for each followed by `;` (section 7) | |
| `WHILE c` ... `ENDWHILE` | loop while `c` is true, tested at the top | V |
| `WIDTH n` | a new line after `n` characters printed; `WIDTH 0` none | |

**Assigning to the system's values:**

| | |
|---|---|
| `HIMEM=a` | lower the top of BASIC's memory |
| `LOMEM=a` | move the variables (and clear them) |
| `PAGE=a` | use the program at `a`, or an empty one there; the old one stays where it was (word-aligned; "Bad PAGE" outside BASIC's memory) |
| `PTR#c=n` | move in a file; past the end, the file is extended with zeros |
| `TIME=n` | set the clock |
| `TIME$=s$` | set the date and time: `"Wed,30 Dec 2026.14:31:00"`, only the date (`"30 Dec 2026"`) or only the time (`"14:31:00"`); the weekday is ignored ("Bad time", "Bad date"); the calendar clock is set too, if there is one (M) |

**`PRINT`'s items:**

| Item | |
|---|---|
| `;` | no gap; at the end, no new line |
| `,` | to the next field (`@%`'s width) |
| `'` | a new line |
| `~` | the next number in hexadecimal |
| `TAB(x)` | to column `x` (a new line first if past it) |
| `TAB(x,y)` | to column `x`, row `y` |
| `SPC n` | `n` spaces |

## 6. Functions and values

**Arithmetic**

| Function | |
|---|---|
| `ABS x` | absolute value |
| `ACS x`, `ASN x`, `ATN x` | inverse cosine, sine and tangent, in radians |
| `COS x`, `SIN x`, `TAN x` | in radians |
| `DEG x`, `RAD x` | radians to degrees, and back |
| `EXP x` | e to the power `x` |
| `INT x` | the integer at or below `x` |
| `LN x`, `LOG x` | natural logarithm, base-10 logarithm |
| `PI` | 3.14159265 |
| `RND` | a random 32-bit integer |
| `RND(n)` | `n` > 1: an integer from 1 to `n`; 1: a real from 0 to below 1; 0: the last again; negative: sets the seed |
| `SGN x` | -1, 0 or 1 |
| `SQR x` | square root (exactly rounded) |

**Strings**

| Function | |
|---|---|
| `ASC s$` | the first character's code (-1 for "") |
| `CHR$ n` | the character with code `n` |
| `EVAL s$` | the value of the expression in `s$` |
| `INSTR(s$, t$[, start])` | where `t$` is in `s$`, from position `start` (1), or 0 |
| `LEFT$(s$, n)`, `RIGHT$(s$, n)` | the first or last `n` characters |
| `LEN s$` | the length |
| `MID$(s$, start[, n])` | `n` characters (or the rest) from position `start` |
| `STR$ x`, `STR$~ x` | a number as a string, in decimal or hexadecimal |
| `STRING$(n, s$)` | `s$` repeated `n` times |
| `VAL s$` | the number at the start of `s$` |

**Input**

| Function | |
|---|---|
| `GET`, `GET$` | wait for a key: its code, or as a string |
| `INKEY(n)`, `INKEY$(n)` | wait up to `n` centiseconds for a key: its code or -1, or the key as a string or "" |

`GET` and `INKEY` give the arrow keys the BBC Micro's codes, 136 left, 137 right, 138 down and 139 up, and the
other editing keys R. T. Russell's: 130 Home, 131 End, 132 Page Up, 133 Page Down, 134 Insert, 135 Delete
(17/12/2026; the ROM's own codes for them are 128-137, in another order).

`INKEY(-n)` scans for a particular key (14/12/2026): TRUE while BBC key `n-1` is held down, as on the
BBC Micro: `INKEY(-98)` Z, `INKEY(-67)` X, `INKEY(-74)` Return, `INKEY(-99)` Space, `INKEY(-1)` either
Shift, `INKEY(-2)` either Ctrl, `INKEY(-26)` and `INKEY(-122)` the left and right arrows, `INKEY(-58)` and
`INKEY(-42)` up and down, `INKEY(-114)` f1. Each BBC key is the PS/2 key in its place on a UK keyboard
(f0 is F10, COPY is End; SHIFT LOCK has none). Numbers below -128, and `INKEY$` with a negative number,
give 0 and "". PS/2 keyboards only (the ROM's KM TEST KEY).

**Files**

| Function | |
|---|---|
| `OPENIN name$` | open a file to read: its channel, 1-8, or 0 if there's no such file |
| `OPENOUT name$` | make a new, empty file, open to write and to read back |
| `OPENUP name$` | open an existing file to read and write (0 if there's none) |
| `BGET#c` | the next byte (at the end, &FE, then the error "Eof") |
| `EOF#c` | `TRUE` at the end of the file |
| `EXT#c` | the file's length |
| `PTR#c` | the place in the file |

**The system**

| Value | |
|---|---|
| `ADVAL n` | 0 (no analogue inputs or buffers) |
| `COUNT`, `POS` | the number of characters printed since the last new line |
| `ERL`, `ERR` | the last error's line and number |
| `FALSE`, `TRUE` | 0 and -1 |
| `HIMEM`, `LOMEM`, `PAGE`, `TOP` | the top of memory, the start of the variables, the program's start and end (byte addresses) |
| `POINT(x,y)` | the colour of the pixel at `x,y`, or -1 off the screen |
| `TIME` | centiseconds since it was set |
| `TIME$` | the date and time as the BBC Master's, `"Wed,30 Dec 2026.14:31:00"`: kept by BASIC from the calendar clock (the ULX3S's, read again each minute so as not to drift from it), or from 1 January 2026 where there is none or it isn't set, until `TIME$=` sets it (30/12/2026) (M) |
| `USR a` | run machine code at word address `a`, giving its r1 (section 9) | 
| `VPOS` | always 0 |

## 7. Graphics

**Coordinates** are the BBC Micro's: 0 to 1279 across and 0 to 1023 up the screen, whatever the
mode. They are scaled to the screen's pixels, so a circle is round.

**Modes.** `MODE n` (or `VDU 22,n`) takes the BBC Micro's mode numbers, each the nearest mode of the
ULX3S's colour display, with the BBC's number of colours:

| `MODE` | Pixels | Colours | Text | From |
|---|---|---|---|---|
| 0, 3 | 640 x 400 | 2 | 80 x 50 | |
| 1 | 320 x 256 | 4 | 40 x 32 | |
| 2 | 160 x 256 | 16 | 20 x 32 | |
| 4, 6, 7 | 320 x 256 | 2 | 40 x 32 | |
| 5 | 160 x 256 | 4 | 20 x 32 | |
| 8 | 512 x 256 | 2 | 64 x 32 | O |
| 9 | 512 x 256 | 16 | 64 x 32 | O |
| 10 | 320 x 256 | 4 | 40 x 32 | O |
| 11 | 320 x 256 | 16 | 40 x 32 | O |
| 12 | 160 x 256 | 16 | 20 x 32 | O |
| 13 | 640 x 400 | 2 | 80 x 50 | O |
| 14 | 640 x 400 | 4 | 80 x 50 | O |
| 15 | 640 x 200 | 16 | 80 x 25 | O |

BASIC starts in the CLI's screen: `MODE 8` on the Tang Nano 20K, which has only `MODE 8`, and the 80 x 50 of
`MODE 13` on the ULX3S. A shadow mode (128 up) is its
number less 128 (M); any other mode, and any the system hasn't, is `MODE 8`. So programs written for the BBC
Micro or the Agon run unchanged, in fewer colours if need be. `MODE` clears the screen, shows the cursor, and
resets the colours, the palette, the graphics origin, the pen and the screen's start (`VDU 23,0`).

**Colours.** Colour numbers are taken MOD the mode's colours, as on the BBC Micro. Where a mode has fewer
colours than the display's (`MODE 4` to `7`), the display's other colours repeat the mode's, so EOR and
invert give the BBC's results. `GCOL a,c` sets the foreground colour `c` (`c` + 128: the background) and
the action `a`:

| `a` | Action |
|---|---|
| 0 | store |
| 1 | OR |
| 2 | AND |
| 3 | EOR |
| 4 | invert |

What each logical colour looks like is set by `VDU 19` or `COLOUR l,...`, below. The defaults are the BBC's:
black and white; black, red, yellow and white; or the 16 colours (8-15 flashing). On the Tang Nano's display
logical colours 0 and 1 are the background and the foreground of everything on the screen.

**`PLOT k,x,y`.** `k AND 4` means absolute coordinates (otherwise relative to the last point).
`k AND 3` picks how to draw:

| `k AND 3` | Draws with |
|---|---|
| 0 | nothing (a move) |
| 1 | the foreground colour |
| 2 | inverting |
| 3 | the background colour |

The shape is `k` minus `k AND 7`:

| `k` | Shape | From |
|---|---|---|
| 0-31 | a line from the last point (dotted lines are drawn solid) | |
| 64-71 | a point | |
| 80-87 | a filled triangle, with the last two points | |
| 96-103 | a filled rectangle, the last point the opposite corner | |
| 144-151 | a circle's outline: centred on the last point, through `x,y` | M |
| 152-159 | a filled circle | M |
| 192-199 | an ellipse's outline: centred on the point before last; the last point on it, level with the centre; `x,y` its top (which slants it) | M |
| 200-207 | a filled ellipse | M |

Other shapes only move. `MOVE x,y` is `PLOT 4,x,y`, and `DRAW x,y` is `PLOT 5,x,y`.

**`VDU` codes** acted on (the others below 32 are taken with their parameters and ignored); a code with
parameters works from `PRINT` too (`PRINT CHR$31+CHR$10+CHR$5`), as on the BBC Micro:

| Code | |
|---|---|
| 4, 5 | text at the text cursor (4, the usual), or at the graphics cursor (5), as on the BBC Micro (30/12/2026): with `VDU 5` a character is drawn with its top left at the graphics cursor, only its set pixels, in `GCOL`'s colour and action, and the graphics cursor moves a character on (to the next line at the right edge). The codes below then move the graphics cursor: 8, 9, 10, 11, 13, 30 and 31 (and `TAB(x,y)`: the cell's top left); 12 is `CLG` and home, 127 a step back and the cell cleared. `MODE` ends it |
| 12 | `CLS` |
| 14, 15 | page mode on, off (section 1) |
| 16 | `CLG` |
| 17,c | `COLOUR c` |
| 18,a,c | `GCOL a,c` |
| 19,l,p,r,g,b | the palette: logical colour `l` shows as the BBC's physical colour `p` (0-7: 1 red, 2 green, 4 blue; 8-15 flashing between `p`-8 and its opposite), or with `p` 16 (V, R) or 255 (the Agon) as the red, green and blue that follow (0-255; the display has 16 levels of each, the Tang Nano's two, and no flashing); `p` 24 sets the border's colour to `r`, `g`, `b` (V) |
| 20 | the default text and graphics colours and palette |
| 22,n | `MODE n` |
| 23,0,r,v,0,0,0,0,0,0 | the BBC Micro's 6845 register `r` set to `v`. Registers 12 and 13 (the high and low parts) are the screen's start, for hardware scrolling: in the BBC's units (a character cell, one byte of a line by 8 lines: 2 pixels across in `MODE 2`, 4 in `MODE 1` and `5`, 8 in the two-colour modes), from the BBC's screen address for the mode (`&3000` in `MODE 0`-`2`, so `&600` in the registers; `&4000` in 3, `&5800` in 4 and 5, `&6000` in 6, `&7C00` in 7), wrapping within the BBC's screen size. Modes 8-15 count from 0. Taken at the next vertical blanking. Other registers are ignored, as is all of it on the Tang Nano |
| 23,1,n | the text cursor: `n` 0 hides it, other values show it |
| 23,c,r0,...,r7 | character `c` (32-255) defined: eight bytes, the top row first, the leftmost pixel in each byte's top bit, as on the BBC Micro (14/12/2026). Characters already on the screen keep their old shape; the next reset or `g` restores the font. The other VDU 23 commands are ignored |
| 25,k,x;y; | `PLOT k,x,y` |
| 26 | the graphics origin back to 0,0 |
| 29,x;y; | the graphics origin |
| 30 | the text cursor home |
| 31,x,y | `TAB(x,y)` |
| 8, 9, 10, 11, 13 | the text cursor left, right, down, up, to the line's start |
| 32 and up | printed |

`COLOUR l,p` is `VDU 19,l,p,0,0,0`, and `COLOUR l,r,g,b` is `VDU 19,l,16,r,g,b` (R).

## 8. Files

A file's name is the card's, from the CLI's current directory (from the root if it starts with `/`;
`..` is the parent). A name with a `:` is a stream instead: `UART:` the serial port, `SD:path` a file.

- Programs: `SAVE`, `LOAD`, `CHAIN` (section 2). Text files can be read with the CLI's `type` and
  written with any editor; lines may end with LF, CR or both.
- Data: open a channel with `OPENIN`, `OPENOUT` or `OPENUP` (up to 8 open), then `BGET#`, `BPUT#`,
  `INPUT#`, `PRINT#`, `PTR#`, `EXT#`, `EOF#`, and `CLOSE#` at the end. Files still open are closed when
  BASIC ends.
- `PRINT#` writes in BBC BASIC's format, so files made on the BBC can be read: an integer is &40 and
  its 4 bytes, high first; a real &FF and its 5 bytes; a string 0, its length and its characters,
  last first.

## 9. Machine code and the assembler (O)

OPC7 BASIC assembles OPC7 code, not 6502, Z80 or ARM. `[` starts assembly and `]` ends it. The
statements are separated by `:` or line ends, and the mnemonics are lower case:

```
10 REM USR(sum) is A%+(A%-1)+...+1
20 DIM code% 100
30 FOR pass=0 TO 2 STEP 2
40 P%=code% DIV 4
50 [OPT pass
60 .sum mov r4, r0        \ the total
70 .loop add r4, r1       ; add r1, then count it down
80 sub r1, r0, 1:nz.lmov pc, loop
90 mov r1, r4
100 mov pc, r13
110 ]
120 NEXT
130 A%=100:PRINT USR(sum)
```

This prints 5050. The two passes (`OPT 0`, then `OPT 2`) let `loop` be used before it is defined.

- `P%`, labels, `CALL` and `USR` take **word** addresses: hence `P%=code% DIV 4`.
- `.label` sets the variable `label` to `P%`.
- `OPT n` controls the pass: 1 lists the code, 2 reports errors, 4 stores the code at `O%`.
- `EQUD` stores words and `EQUS` strings; `\` or `;` starts a comment.
- `CALL` and `USR` pass `A%` to `G%` in r1 to r7. `USR` gives r1 back. The code returns with
  `mov pc, r13`, keeping r8-r12 and r14.
- A BBC Micro program's calls to the MOS (`CALL &FFEE` and the like) give an error naming the call,
  such as "OSWORD not supported".

The details are in [basic.md](basic.md), and the instructions in the OPC7 manual ([manual.md](manual.md)).

## 10. Errors

An error stops the program and prints its message and line, unless `ON ERROR` is set. `ERR` and
`ERL` give its number and line, and `REPORT` prints its message.

| Number | Message |
|---|---|
| 0 | errors without a number: "No room", "STOP", "Bad PAGE", "Bad HIMEM", "Bad LOMEM", "Silly", "Line too long", "Bad line numbers", "Too many libraries" (`INSTALL`: 8 at most), "Bad time", "Bad date", "Out of range", "Not BBC BASIC II", "Can't open the file", "Not open for reading", "Not open for writing", "Bad address", "CALL parameters not supported", "OS... not supported", and the assembler's: "Bad mnemonic", "Bad operand", "Bad predicate", "Register expected" |
| 4 | Mistake |
| 5 | Missing , |
| 6 | Type mismatch |
| 7 | No FN |
| 9 | Missing " |
| 10 | Bad DIM |
| 11 | DIM space |
| 12 | Not LOCAL |
| 13 | No PROC |
| 14 | Array |
| 15 | Subscript |
| 16 | Syntax error |
| 17 | Escape |
| 18 | Division by zero |
| 19 | String too long |
| 20 | Too big |
| 21 | -ve root |
| 22 | Log range |
| 23 | Accuracy lost |
| 24 | Exp range |
| 25 | Bad MODE |
| 26 | No such variable |
| 27 | Missing ) |
| 28 | Bad hex |
| 29 | No such FN/PROC |
| 30 | Bad call |
| 31 | Arguments |
| 32 | No FOR |
| 33 | Can't match FOR |
| 34 | FOR variable |
| 35 | Too many FORs |
| 36 | No TO |
| 37 | Too many GOSUBs |
| 38 | No GOSUB |
| 39 | ON syntax |
| 40 | ON range |
| 41 | No such line |
| 42 | Out of DATA |
| 43 | No REPEAT |
| 44 | Too many REPEATs |
| 45 | Missing # |
| 46 | Not in a 'WHILE' loop |
| 47 | Cannot find 'ENDCASE' |
| 48 | 'OF' missing |
| 49 | Cannot find 'ENDWHILE' matching this 'WHILE'; Cannot find matching 'ENDIF' for this 'IF' or 'ELSE' |
| 180 | Dir not empty |
| 189 | Access violation |
| 192 | Too many open files |
| 196 | File exists |
| 198 | Disc full |
| 204 | Bad name |
| 214 | File not found |
| 220 | Syntax (a star command without its name) |
| 222 | Channel |
| 223 | Eof |
| 254 | Bad command |

## 11. Not supported, or different

- No sound: `SOUND` and `ENVELOPE` are checked, then ignored.
- `TRACE` is ignored, and on the Tang Nano so is `COLOUR c` with `c` below 128. `VPOS` is always 0, and `INKEY` with a number below -128 always 0.
- `CALL` takes no parameter list after the address.
- No `$` or `|` indirection. The functions `LEFT$` and `RIGHT$` need their second argument (their assignment forms don't).
- From R. T. Russell's later BASICs: no 64-bit `%%` variables, `]` indirection, `PTR()` of arrays, array slices,
  `SUM`, `EXIT`, `<<<`, `MOD=` or `PRIVATE`, and `FN` and `PROC` names can't end in `$`, `%` or `&`. His `bigint` library
  (and `bigdemo`) therefore doesn't run, nor `datelib`'s `FN_date$`; its other functions do. `ON TIME`'s events
  aren't queued: those falling due while its handler runs give one more call, after its `RETURN`.
- A BBC program's 6502 or Z80 assembler, its MOS calls, and its `?&FE..` hardware accesses won't work. The
  6845's screen start (`?&FE00`, `?&FE01`) can be set with `VDU 23,0` instead. The display doesn't wrap at the
  screen's end as the BBC's does: below it is the next screen's memory, which a program that moves the screen
  can clear first.
- `PRINT` prints numbers as BBC BASIC II does (`0.05` as `5E-2`). Matrix Brandy, which uses 64-bit
  doubles, can differ in the ninth digit.
