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

## 2. The card's commands: an SD pack in the jump block (done 03/12/2026)

In the ROM (assembler, `system/firmware/opc7sys_sd.s`), because the boot (section 5) needs them
before any program is loaded. Pack 8, 0x0900; the calls in detail are in `doc/jumpblock.md`:

| Call | In | Out |
|---|---|---|
| SD INIT | | r1 the state, C set; failed: r1 0, C clear, r2 where it failed |
| SD READ BLOCK | r1 block number, r2 address | the 512 bytes as 128 words (buf%i byte i); r1 1, C set; failed: r1 0, C clear, r2 the error |
| SD STATUS | | r1 the state: 0 not started, else bit 0 ready, bit 1 SDHC, bit 2 version 2 |
| SD WRITE BLOCK | r1 block number, r2 address | later (section 6), at the pack's end |

The start-up (80 clocks, CMD0 until 0x01, CMD8, ACMD41 until ready, CMD58; CMD16 for SDSC) at
400 kHz, then reads at 20 MHz; timeouts on every wait. SDHC and SDSC cards, version 1 or 2: the
card model (`sdcard_model.v`) plays all three (`SDTYPE=1` or `2` for `sysrun.sh`). About 240
words: the ROM's routines now end at 0x0EB8, leaving about 330 words to 0x0FFF (and 0x0006-0x01FF,
0x0400-0x05FF) for the boot's FAT reading.

Tests: `software/sdtest.s` (assembler) and `software/sdread.b` (BCPL: `sys(Sys_ext, SD_INIT)`,
`callrom(SD_READ_BLOCK, block, buf)`; the partition's first 256 blocks summed and timed). On the
board with a 16 GB card: 320 KB/s, the card's access time (about 1.1 ms a block before its data)
the most of it; simulation, without that wait, 1.3 MB/s at 81 MHz. CMD18 (several blocks a
command) would save most of the wait, if loading programs needs it.

## 3. FAT: a BCPL module, read-only first (done 04/12/2026)

`software/fat.b`, a module like `streams.b` and `devices.b`, linked into every program that GETs
`opc7sys` (both routes); about 300 lines. Its calls are globals 260-268 (`opc7sys.h`):

| Call | What |
|---|---|
| `fatmount()` | start the card, find the filesystem: TRUE, or FALSE (`fatresult2`: `fe_nocard`, `fe_nofs`, `fe_read`). The others mount the card the first time; mount again after changing cards |
| `fatopen(path)` | a handle for a file or a directory, or 0 (`fe_notfound`) |
| `fatrdch(h)`, `fatread(h, v, n)` | the next byte (or `endstreamch`); up to n bytes into `v%0` onwards, how many |
| `fatsize(h)`, `fatclose(h)` | a file's size (a directory's: `maxint`); close |
| `fatdir(path, fn)` | `fn(name, attr, size, written)` for each entry but `.`, `..` and the volume label: how many, or -1; `written` is the FAT date << 16 \| the FAT time (31/12/2026; the CLI's `fatdatestr` shows it as yyyy-mm-dd hh:mm) |
| `fatinfo()` | 16 or 32 once mounted, else 0 |

- The filesystem: the first FAT partition in the partition table, or one from block 0 (a card
  formatted without a table). FAT16 and FAT32; FAT12 is refused. Cards up to 32 GB come formatted
  FAT32; larger ones come as exFAT, which isn't supported: they would need formatting as FAT32.
- Cluster chains followed through the FAT, with one block of it cached; each handle has a buffer of
  one block and remembers where it is in its chain, so reading straight through costs one FAT
  lookup a cluster.
- Paths `dir/sub/name` (a leading `/` allowed, `\` as `/`); each part matched, in either case,
  against the long name or the 8.3 name. Long names are listed when present (characters past 126
  as `?`); creating them comes with writing.

## 4. BCPL streams (done 04/12/2026)

`streams.b` now has devices of files: `adddevopen(name, openfn)`, and `findinput("SD:dir/file.txt")`
calls the device's `openfn(path, write)`, which makes a new stream for the file; `endread` (or
`endstream`) closes it through its `scb_endfn`. `devices.b` adds `SD:`, read-only for now:

    findinput("SD:dir/file.txt")    characters, then endstreamch at the end
    findoutput("SD:out.txt")        0 until writing exists (section 6)

The bytes are the file's, as they are: a text file from a PC has a carriage return before each
new line.

Tests: `software/fattest.b` on the test images (`mksdimg.py` puts files there with mtools: a long
name, directories two deep, a file of many clusters, an empty one, a root directory of several
blocks; the files' times fixed, so the images are the same at every build): FAT16 with clusters of
2 blocks, FAT32 with clusters of 1, both routes, the three kinds of card. `software/sddir.b` lists
the card's root and the directories in it, for the board.

## 5. Programs on the card, and the CLI

**A program file format (done 04/12/2026).** On the card, a binary file (`.BIN`): 8 words of
header, then the program's words from its load address to its end (gaps as zeros), each word 4
bytes, the lowest first, so a file read into memory gives the words:

| Word | |
|---|---|
| 0 | "OPC7" (0x3743504F) |
| 1 | the load address (0x02000 or above; 0x01000 before the 8K ROM, 05/12/2026) |
| 2 | the number of words |
| 3 | the entry address (the load address for sial2opc.py's programs) |
| 4 | the checksum: the words and it sum to 0 (mod 2^32) |
| 5 | the version, 1 |
| 6, 7 | 0 |

`system/mkbin.py prog.hex out.bin` makes it; `sysrun.sh` makes `build/.../<prog>.bin` for every
program, beside the `.hex`.

**Booting (done 04/12/2026).** At reset the loader calls the ROM's `boot`
(`system/firmware/opc7sys_boot.s`, in the gap at 0x0010-0x01FF, which it nearly fills: about 490 words, its
messages a character a word). After power-on
or the button S1 it starts the card, finds the FAT filesystem (FAT16 or FAT32; the first FAT
partition, or from block 0), and looks in the root directory for `CLI.BIN` (its 8.3 name). Found,
with a good header: it prints `boot: CLI.BIN`, zeroes RAM from 0x02000 (as the loader's `z`),
loads the words, checks the checksum, and runs it as the loader's `g` does, but with its output
(`CON_OUT`) to the screen as well as the UART when there is a display: it is the console. Otherwise it prints
why (`boot: no SD card`, `no FAT filesystem`, `no CLI.BIN`, `CLI.BIN is not a program`, `is too
short`, `'s checksum is wrong`) and the loader carries on.

After a break on the UART the ROM doesn't look at the card: the system has a flag for which reset
came last (I/O 0x31 bit 0, `RESET_ST`: set by a break, cleared by power-on and S1). `sysload.py`
resets with a break, so loading over the UART works whatever the card holds, while S1 brings the
CLI back. The boot takes about 75 ms at 81 MHz, most of it zeroing RAM.

Tests: `BOOT=1 ./sysrun.sh prog` puts the program on a card image of the run's own as `CLI.BIN`,
starts from power-on with nothing loaded and no `g`, and compares what follows `boot: CLI.BIN`
(FAT16, FAT32, an SDSC card, a program at 0x20000, both routes; not programs that check the
screen's contents, such as streamtest, whose output now goes there too, nor the card's, such as
fattest: CLI.BIN is an extra file); `BOOT=badsum` spoils the
checksum, which must be refused; `SIMARGS=+break_at=N` and `+resets=1` with BOOT give a break
(the loader) and the button (booted again). On the board: copy a program's `build/<prog>/<prog>.bin`
to the card as `CLI.BIN`.

**A resident CLI.** The CLI is loaded at 0x2000 (0x1000 until the ROM became 8K words, 05/12/2026) as programs are now, and applications are built
for a higher address, so the CLI stays in memory while one runs and resumes when it ends:

| Words | Use |
|---|---|
| 0x00000-0x01FFF | the boot ROM (8K words since 05/12/2026), instructions only; read as data, the system's tables (RAM, reserved) |
| 0x02000-0x1FFFF | the CLI: its code and globals, its frames, its heap (getvec) and its stack |
| 0x20000-0xFFEFF | an application: its code from 0x20000, its frames, its heap from 0xFEFFF down, its stack from 0xFFDFF down (as programs have now; 0xFFEFF until 21/12/2026) |
| 0xFFF00-0xFFFFF | the system space |

The CLI reads the application's file into its region (refusing one built for below 0x20000), and
calls its entry; the application returns to the CLI when it ends. Its region is cleared first, 8
words a turn: about 26 ms at 81 MHz (07/12/2026; 90 ms a word a turn). If it crashes, the reset button
brings the CLI back from the card. When the application returns, the CLI puts back what it may have
changed (07/12/2026): the jump block's vectors, the interrupt handlers and mask, the graphics pen and
the console's outputs, and (08/12/2026) the display's control register, so the text cursor and the
colours (BASIC's `VDU 23,1,0` and `VDU 19`), as they were before it ran, and it stops timer 2. Otherwise a program that
redirected a call or installed a handler (BASIC's assembler makes that easy) would leave it pointing
into its region, which the next program's load clears.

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

**The CLI itself (done 04/12/2026).** `software/cli.b`, built for 0x2000 with its heap below
0x20000 (`cli.heapstart`, which `sysrun.sh` reads as `HEAPSTART`; its stack is the system's, at
0xFFDFF down, shared with the programs it runs). It sets mode 5, 80 x 50 text, where the build has it (the
ULX3S's colour display; 22/12/2026), else stays in mode 0's 64 x 32 (the Tang Nano); a program that changes the
mode has the CLI's back when it ends. It prints `OPC7 CLI`, mounts the card and reads
lines from the console (the keyboard or the UART), edited with the line editor (10/12/2026,
`software/edit.h`, shared with BASIC: the keys below; Esc abandons the line). A word in double quotes
may have spaces (`type "A long file name.txt"`).

| Keys | | |
|---|---|---|
| Left, Right | ^B, ^F | back or forward a character |
| Home, End | ^A, ^E | to the line's start or end |
| Backspace | ^H (DEL, 127, too) | delete the character before the cursor |
| Delete | ^D | delete the character at the cursor |
| | ^K | delete from the cursor to the end |
| | ^U | clear the line |
| Up, Down | ^P, ^N | the lines entered before (8 kept), older and newer; Down past the newest gives back the line being typed |
| Enter | | take the line |

Every key has a Ctrl one, for the MAX keyboard and for serial terminals, which send the arrow keys
as Esc sequences. On the screen the cursor goes back over a wrapped row; a serial terminal's may
not, so there a line longer than the terminal is wide can look wrong while it is edited (the line
itself is right).

The prompt is `CLI ` and the current directory, `CLI /> ` at the root and `CLI /GAMES> ` in `GAMES`, so that it
isn't mistaken for BASIC's `>` (23/12/2026). The commands:

| Command | |
|---|---|
| `dir [path]`, `ls` | a directory: names, sizes, `/` for directories, the dates and times written (31/12/2026) |
| `cd [path]` | the current directory (`..`, `/`; no argument: the root), shown in the prompt |
| `type file`, `cat` | a text file |
| `cls` | clear the screen |
| `mount` | read the card again, after changing it |
| `mkdir path`, `md` | a new directory (07/12/2026) |
| `del path`, `rm` | delete a file, or an empty directory |
| `ren from to`, `mv` | rename; to an existing directory, the entry moves into it |
| `copy from to`, `cp` | copy a file; to an existing directory, the copy goes into it |
| `mem` | the CLI's heap: words free, the largest block |
| `date [yyyy-mm-dd hh:mm[:ss]]` | the calendar clock (the ULX3S's), shown, or set (30/12/2026); "no calendar clock, or it isn't set" on the Tang Nano, or before it is set; setting it, "not a date and time from 2000 to 2099" for a bad one, "no calendar clock (it didn't answer)" if the clock doesn't answer (31/12/2026) |
| `fm` | the file manager (below, 08/12/2026) |
| `recv name` | a file received over the UART, from `system/sendfile.py` (below, 08/12/2026) |
| `help`, `quit` | |
| *name* | run *name* or *name*`.BIN`, from the current directory, then the root |

While a program runs, `CLI_CWD` and `CLI_LINE` (0xFFF25 and 0xFFF26, `opc7sys.h`'s `cli_cwd` and
`cli_line`) are the current directory and the command's line, as BCPL strings (05/12/2026). The
CLI's stack frames, where they are, stay above the program's stack. BASIC uses them for its files'
names and to `CHAIN` the program named after `basic`.

Names are matched without regard to case, long names included. Running a program: the header
checked (a program, built for 0x20000 up), 0x20000-0xFDFFF zeroed, the words read, the checksum
checked, the caches flushed, `CLI_RUN` set and the entry called; afterwards `CON_OUT` is put back.
Programs using the system's library get `heap.b`'s `getvec` and `freevec` (04/12/2026, below), so
the CLI's closed handles and streams are given back; its `mem` command shows the heap's free words
and largest block, the same before and after its test's commands.

Tests: `BOOT=1 ./sysrun.sh cli` boots it from a card image which also holds the programs listed in
`software/cli.sdfiles` (`HELLO.BIN`, `SUBDIR/CMP.BIN`, built for 0x20000), with `cli.stdin`'s
commands, against `cli.expected` (`expected/cli.vary`: the program files' sizes differ with CG).
For a real card, `system/mkcard.sh` makes `build/card/`: `CLI.BIN` and a set of programs built for
0x20000; copy its files to the card's root.

### fm, the file manager (08/12/2026)

`fm` (`software/fm.h`, part of the CLI) shows two panels of directory entries on the display, in
the style of Norton Commander. Both start in the current directory; on leaving, the CLI's directory
is the active panel's. It takes its size from the mode (22/12/2026): below, the 64 x 32 screen; at 80 x 50 each
panel is 39 columns, its names 30, with 44 rows of entries, and the last five rows the same. Row 28 shows the
selected entry's date and time written (31/12/2026), its name cut to make room.

```
/                              |/SUBDIR                     (row 0: the active one inverted)
 SUBDIR                   <DIR>| ..                    <DIR>
 A long file name.txt        27| Deeper                <DIR>
*BIG.BIN                  40000| CMP.BIN               14844
 ...                           |                            (rows 1-26)
----------------------------------------------------------- (row 27)
BIG.BIN 40000 bytes  2025-12-04 00:00       49 files 1 dir (row 28: the selection, or the marked)
Delete BIG.BIN? (Y/N)                                       (row 29: messages and questions)
> dir                                                       (row 30: the command line)
1 Help 2 Name 3 View 5 Copy 6 Move 7 Mkdir 8 Del 10 Quit  ? help
```

Directories come first, then files by name (either case); `*` marks an entry, and the selected one is
inverted in the active panel. Every key has a Ctrl one, for a keyboard without function, page or
arrow keys (the MAX II to come) or a terminal on the UART:

| Keys | | |
|---|---|---|
| Up, Down, PgUp, PgDn, Home, End | ^P ^N ^B ^F ^A ^E | move the selection |
| Tab | ^I | the other panel |
| Enter | ^M | run the command typed; else open a directory, run a `.BIN`, BASIC with a `.BAS` or `.BBC`, view anything else |
| Right | ^O | into a directory |
| Left; Backspace with nothing typed | ^U | up a directory (the one left selected) |
| Insert | ^T | mark or unmark, and down: Copy, Move and Delete act on the marked entries, else the selected one |
| F1 | `?` with nothing typed | help |
| F2 | ^G | the selected name into the command line (`basic` before a `.BAS` or `.BBC`), for arguments |
| F3 | ^V | view a file, a screen at a time |
| F5, F6 | ^C, ^R | copy, move: to the other panel's directory, asked first (so it can be changed: a new name renames) |
| F7 | ^K | make a directory |
| F8, Delete | ^D | delete, asked first (a directory only when empty) |
| F10 | ^Q | back to the CLI |
| | ^L | draw the screen again |
| Esc | | clear the command line; at a question, no |

What is typed goes to the command line; Enter runs it as a CLI command in the active panel's
directory, on the plain console (so its output also goes to the UART), then waits for a key. A
program run from `fm` comes back to it the same way. A name with spaces is given in quotes, which
BASIC now takes too (`basic "My program.bas"`). The panels hold up to 1000 entries each (12,000
words of names); `fm` takes about 26K words of the CLI's heap while it runs and gives them back.
Copying directories isn't done (moving them is). `cli.stdin`'s `fm` part drives it with the Ctrl
keys over the UART: a directory made, files copied (two marked), one renamed by editing the move's
destination, one deleted, a command and a program run, and the results checked from the CLI.

### recv and sendfile.py: files over the UART (08/12/2026)

So that programs and BASIC files needn't go by swapping the card: with the CLI at its prompt,

```
system/sendfile.py build/card/BASIC.BIN             # to BASIC.BIN in the CLI's directory
system/sendfile.py prog.bas games/prog.bas --run    # then run it (basic games/prog.bas)
system/sendfile.py x.BIN --cmd "x 10" --terminal    # or a command, with a terminal after
```

`sendfile.py` types `recv name` (in quotes if it has spaces), waits for `recv: ready`, then sends
`OPCS` and the length, and the file in blocks of 1024 bytes, each followed by its CRC-32 (zlib's).
The CLI writes each block to the card before answering it: ACK; NAK if the CRC is wrong (the block
is sent again, up to 10 times); CAN if it stops (a card error), with its reason. As the sender
waits for each answer, the UART's 64-byte FIFO can't overflow during a card write. A byte that
takes over 5 s, or Esc on the keyboard, stops `recv`; a stopped file is deleted. With `--run` the
file is then run (a `.bas` with BASIC) and the output shown until quiet (`--idle`), or with
`--terminal` an interactive terminal. At 115200 baud a file goes at about 10 KB/s.

Tests: `system/recvtest.sh` (and `CG=1`) boots the CLI with `sendfile.py --stream`'s bytes as its
input: a program received with one block's CRC spoiled, then run; a text file with a space in its
name, typed; `recv` without a name, and a stream that isn't `sendfile.py`'s; against
`software/recvtest.expected`.

## The heap (04/12/2026)

BLIB's `getvec` only moved the syslib's heap pointer down (`Sys_getvec`), `freevec` gave nothing
back, and running out wasn't noticed: the heap went on into the frames. `software/heap.b` replaces
them for programs using the system's library (`sysrun.sh` links it after the library on both
routes, so its definitions take globals 25 and 27, and the library's own calls come to it too): a
first-fit allocator over a free list in address order, a size word before each block (negative
while in use, so freeing a bad pointer or freeing twice is caught: it aborts), merging a freed
block with its free neighbours, and `getvec` giving 0 when nothing fits. `maxvec()` (global 274)
and `heapfree()` (275) report on it. The arena is taken at the first `getvec`: from the old heap's
top (the program's `--heapstart`) down to a quarter of the way from the BCPL frames' start (G +
0x1000, from where they grow up), which leaves that quarter for the frames. `software/heaptest.b`
tests it: 3000 random gets and frees with each vector's pattern checked, everything merged back
into one block, and filling the arena until `getvec` gives 0.

## 6. Writing files (done 04/12/2026, in simulation)

**The block write.** The SD pack's fourth call, SD WRITE BLOCK (slot 0x0903, `opc7sys_sd.s`): r1
the block number, r2 the address of 128 words (the read's byte order). CMD24, a byte's gap, the
token 0xFE, the 512 bytes, two CRC bytes; then the card's data response (0bxxx00101, accepted)
and its busy time (0x00 bytes) waited out, so the block is on the card when it returns. Errors in
r2: 0 not started, 0x1nn the command's R1, 0x2nn the data response, 0x300 still busy after about
half a second. The ROM now ends at 0x0F05.

`sdcard_model.v` takes CMD24 (with BUSY_W bytes of busy) and logs each block written to
`sdwrites.hex`; after a run `sysrun.sh` applies the log to a copy of the image (`sdapply.py`,
`sdafter.img`), and a program's `<prog>.sdcheck` script, if it has one, adds what it finds there
to the output compared. `software/sdwrite.b` writes the partition's last two blocks with
patterns, reads them back, times 64 writes and restores them; its check confirms the image ends
as it started.

**FAT writing** (`fat.b`): `fatcreate(path)` gives a handle for writing a file from its start; an
existing file is emptied in place (its clusters freed, its long name kept); a new one gets an 8.3
entry if its name is 8.3 (a name in lower case stays lower case through the entry's case flags), and
otherwise (07/12/2026) a long name, in pieces of 13 characters before an 8.3 alias made as Windows
makes them: `A new long name.txt` is `ANEWLO~1.TXT`, the first of `~1` to `~4` that's free, then two
characters and four hex digits of a hash of the long name (`LO1A2B~1`), so that many similar names
don't each try every number. Names with `"*/:<>?\|`, control characters, or a space or dot at the end
are refused (`fe_badname`). A subdirectory that is full is made a cluster longer, as often as a long
name's entries need (FAT16's root can't be: `fe_full`). `fatwrch`, `fatwrite` add bytes; `fatclose` writes the
last block, the FAT and the entry (first cluster, size, date). `fatdelete(path)` marks the entry
and its long name's pieces deleted and frees its clusters; a directory only if it is empty
(`fe_notempty`), a read-only file not at all (`fe_denied`). `fatmkdir(path)` makes a directory: a
cluster with its `.` and `..` (`..` is 0 for the root, FAT32's too, as the specification has it).
`fatrename(from, to)` renames an entry or moves it to another directory: the new entry is written
(with the old one's attributes, dates, cluster and size) before the old one and its long name's
pieces are deleted, so a failure leaves the file under its old name; a directory that moves gets its
`..` changed, and can't move into itself or below it (`fe_denied`); a name already taken is
`fe_exists`, except the same entry in another case. The FAT is changed through its one cached block, written to every copy;
free clusters are found from a hint onwards; FAT32's FSInfo free count is set to unknown at the
first change (fsck.fat notes it, and systems count again). Files get the date and time from the
calendar clock (`rtcget`, below), or, with none or it not set, a fixed date (`fat_date`). `findoutput("SD:path")` gives a stream that writes a file (`devices.b`).
`fatupdate(path)` (07/12/2026, for BASIC's `OPENUP`) gives a handle for reading and writing an existing
file, and `fatseek(h, pos)` moves within it (up to its size); a write handle follows the file's chain
(clusters added only at its end) and reads a block that holds data before changing it, and a changed
block is written before another is read. `findupdate("SD:path")` gives such a stream.

`software/fatwrite.b` makes, overwrites, empties and deletes files (one with a long name), writes
a 70000-byte file, fills a directory past two clusters, checks the errors, writes through a
stream, and reads everything back before and after mounting again; `fatwrite.sdcheck` then runs
`fsck.fat -n` on the image (no errors) and reads the files with mtools. FAT16 and FAT32, SDSC
cards, and CG at 81 MHz with the SDRAM.

`software/fatdirs.b` (07/12/2026) makes files with long names (one in four pieces, aliases with `~2`
and the hashed form), a directory of 20 files with long names over more than one cluster, directories
two deep, renames in place, in a change of case, and across directories (files, and directories up
and down, following their `..` afterwards), deletes empty directories and files by their aliases,
checks the errors, and reads everything back before and after mounting again; `fatdirs.sdcheck` runs
`fsck.fat -n` and lists the directories with mtools, 8.3 names beside long ones. FAT16 and FAT32.

**The calendar clock (30/12/2026).** The ULX3S has a Microchip MCP7940N with a battery holder, on I2C (shared
with the GPDI connector's DDC, pins B19 SDA and E12 SCL). The system drives it from GPIO bits 28 (SCL) and 29 (SDA)
as open-drain lines: a direction bit set (`0x12`) pulls its line low, cleared lets the pull-up raise it, and the
input bits (`0x10`) read the lines; `devices.b` does the I2C at about 100 kHz. `rtcget(v)` gives TRUE and the
year, month, day, hour, minute, second and weekday in `v!0` to `v!6`, or FALSE if there is no clock (the Tang Nano:
its lines read 0) or its oscillator is off (never set, or its power lost without a battery); `rtcset(v)` sets it
(2000-2099), stopping the oscillator first as the datasheet says, and sets VBATEN so that a battery keeps it.
Files get its date and time (`fat.b`), BASIC's `TIME$` starts from it and `TIME$=` sets it, and the CLI's `date`
shows and sets it. In simulation `sys_tb.v` has a model of it (`mcp7940_model.v`; `+rtcset` starts it set,
`+rtcdebug` shows its bytes), and `software/rtctest.b` tests the calls.

## Order of work

1. The SPI master, its testbench and the SD card model; then reading a block from a real card.
2. The SD pack in the ROM.
3. `fat.b`, read-only, and the `SD:` streams.
4. The program file format, the start-up changes, the ROM's boot from the card and the CLI.
5. Writing files.

Each step stands on its own and can be tested on the board.
