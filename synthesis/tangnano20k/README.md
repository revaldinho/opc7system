# Tang Nano 20K

The OPC7 system (`../../system`) on the Sipeed Tang Nano 20K (Gowin GW2AR-LV18QN88C8/I7).

| File | |
|---|---|
| `tn20k_sys.v`, `tn20k_sys.cst` | system top level and its pins: 54 MHz from the PLL, the RAM in the in-package SDRAM (1M words; or 16K words of block RAM with `BRAM_ONLY`), UART on the USB serial bridge at 115200 baud, button S1 as reset, LED5 lit when the CPU halts |
| `tn20k_pll.v` | the 27 to 54 MHz PLL |
| `build_sys.sh loader` | the bitstream to keep on the board: the boot loader in ROM, the RAM in SDRAM, the display (`build/loader/tn20k_sys.fs`; `VIDEO=0` without the display) |
| `BRAM=1 build_sys.sh loader\|prog` | the block RAM system (16K words) as before, empty or with a program already in RAM: `build/<prog>.bram/tn20k_sys.fs` (run `../../system/sysrun.sh prog` first) |
| `region.py` | build_sys.sh's placement box for the CPU and caches (`REGION`, off by default; see Placement, 19/12/2026, below) |
| `../seeds.py build/<prog>`, `../place.py build/<prog>/<run>.json` | the critical path of each nextpnr run (Fmax, logic and routing delays, length, ends), and where nextpnr placed each block RAM and hierarchy |
| `sdram_test/` | the SDRAM bring-up test (see SDRAM below) |
| `tangnano20k.cst` | pins for the CPU-only test tops in `../tops` (the `../Makefile` figures) |
| `results.txt` | resource and Fmax figures from `../Makefile` |

The UART pins (69 FPGA TX, 70 FPGA RX) and button S1 (pin 88) follow Sipeed's examples and were
checked on a board on 13/11/2026 (see Results below).

## The boot loader

Since 22/11/2026 the boot ROM holds a loader (`../../system/firmware/opc7sys_loader.s`), so one bitstream runs
any program: build and load it once,

    ./build_sys.sh loader
    openFPGALoader -b tangnano20k build/loader/tn20k_sys.fs      # add -f to keep it in flash

then send programs from the host with `../../system/sysload.py`, which resets the board into the
loader, zeroes the RAM, sends the image as checked records, runs it and shows its output:

    ../../system/sysrun.sh fact                                  # builds (and simulates) the image
    ../../system/sysload.py ../../system/build/fact/fact.hex     # about 6 s to load, then the output

`--stdin file` sends a program its input, `--expect file` checks its output (PASS or FAIL), and
`--terminal` hands over to an interactive terminal after the start. `../../system/sysboard.sh`
runs a list of programs (or every one sysrun.sh has built) that way and checks each one.

At the loader's `> ` prompt in a terminal (115200 baud), `?` lists its commands: `g [addr]` runs a
program (from 0x02000), `r addr [n]` reads memory, `z addr n` zeroes it, `c addr n` sums it, and
`:` lines are records. S1 resets into the loader at any time. So does a break on the UART line, but
the board's USB bridge (a BL616) doesn't pass on real breaks: sysload.py makes one by sending a zero
byte at 9600 baud, which holds the line low for 0.94 ms.

sysload.py zeroes the whole RAM first (1M words: about 1 s), as the emulator's memory starts at
zero. For the block RAM system (`BRAM=1`), give it `--ram-aw 14`: that RAM is 16K words, repeated
through the address space, and the BCPL start-up code places the heap (from 0xFEFFF down) and the
stack frames (from the global vector + 0x1000 up) for a much larger memory, so programs that need
much heap or stack fail there (see Results).

## SDRAM

The GW2AR-18 has a 64 Mbit SDRAM in the package, 2M x 32 bits (4 banks of 2048 rows of 256
columns), on internal pins that yosys, nextpnr and apicula know by their port names (`O_sdram_*`,
`IO_sdram_dq`): they need no constraints. `../../system/hardware/sdram_ctrl.v` drives it at 54 MHz, one word
an access: open page since 06/12/2026 (closed page before: ACTIVATE, then READ or WRITE with auto
precharge; see the results below), CAS latency 2, a refresh every 13 us. Its clock is the system clock inverted, from an ODDR in the clock pin's I/O cell
(`GOWIN` defined), so the SDRAM samples each command half a cycle after it is set, and the phase
doesn't depend on routing. The system (`../../system/hardware/opc7hsys.v` with `SDRAM` 1) puts all the RAM,
0x02000-0xFFFFF, in it: an access holds the CPU port's wait input high for about 6 cycles, the two
ports sharing the SDRAM. Without caches yet, programs run several times slower than from block RAM.

`sdram_test/` is the bring-up test: a tester that writes a pattern to all 2M words (the address, in
all 32 bits, inverted on odd passes), reads them back and reports a line a pass over the UART, with
each word checked as captured 2, 2.5, 3, 3.5 and 4 cycles after its READ. `sdram_test/build.sh`
builds it; `sdram_test_tb.v` simulates it with `../../system/hardware/sdram_model.v`, a model of the part
that checks the command timing.

Bring-up, 22/11/2026: with the clock as `~clk` through general routing, the data came back a cycle
later than the model gave (nextpnr couldn't use dedicated clock routing to the pin); the capture at
3 cycles was right in all of 25 passes (52M words), at 1 and 2 cycles wrong. With the ODDR clock,
captures at 2.5, 3, 3.5 and 4 cycles were all right in 18 passes (38M words) and at 2 cycles wrong:
the data is valid from at most 2.5 cycles after the READ, so the controller captures at 3 (CAP). The
later captures look right partly because nothing else drives the bus after a read. The model's clock
is delayed 8 ns in the testbenches (`T_CLK`) to put its window in the same place.

## Caches

The default system (23/11/2026) has an instruction cache of 4K words (8K until 25/11/2026: see below) and a data cache of 4K words in
front of the SDRAM (`../../system/hardware/opc7_cache.v`): direct mapped, 8 word lines, tags and data in block
RAM, a hit answering in one cycle. The data cache is write-through, without allocation on a store
(a store hit updates its word), with a 4 word write buffer (8 for a3b5a00 only, 06/12/2026: see below; `../../system/hardware/opc7_memsys.v`, which also
shares the SDRAM between the two caches' line fills and the buffer's writes: the buffer is emptied
before a fill, so a fill reads every earlier store). A fill is one SDRAM burst: a READ in each of 8
SDRAM cycles, after a PRECHARGE and an ACTIVATE if its row isn't open. The caches are invalidated by a system
reset and by an OUT to 0x30 (bit 0 instructions, bit 1 data), which the loader's g does. 34 of the
46 block RAMs are in use: the ROM 8, the instruction cache 16 for data and 1 for tags, the data
cache 8 and 1.

The boot ROM is behind the caches: a fill of a line below 0x1000 reads it from the ROM instead of the
SDRAM, a word a cycle, so the ROM is on none of the CPU's own paths.

**Use a nextpnr that has commit 538fd34c (19/11/2026), binary and chip database together.** Before it,
nextpnr did not time the port B address of a dual-port block RAM at all (one line of
gowin_arch_gen.py added the arcs to the wrong cell type). Both caches read the CPU's address on port B,
so the longest paths, a cache's wait through the CPU's stall logic and next PC to the instruction
cache's address, were not in its reports. Figures from before are too high for any design that reads
a block RAM on port B (with the fix and the fanout delays that came with it, e4c78599):

| | seeds | median | best |
|---|---|---|---|
| caches, ROM with ports of its own (c881d2a), placed for 72 MHz | 16 | 68.1 | 75.3 MHz |
| ROM behind the caches, placed for 81 MHz | 31 | 75.3 | 82.2 MHz |
| ROM behind the caches, placed for 72 MHz | 16 | 75.1 | 80.3 MHz |

The same netlist at 81 MHz on the board: placed by the old nextpnr ("88.35 MHz") 5 of 6 programs
failed; placed with only the port B line corrected (81.06 MHz) the same 6 passed, the five that had
always failed at 81 (comptest, mrsort, mrsort2, heapqsort, pesort) among them; placed by the new
nextpnr (82.2 MHz) all 63 programs pass, and 58 of 58 in simulation. So the failures at 81 MHz that
c881d2a puts down to an optimistic estimate were untimed paths.

The 4K word instruction cache (25/11/2026). The longest paths all ended at the instruction cache's
address, which went to 16 block RAMs: about 2.8 ns of a path of 11 was the wiring to them. With 4K words
(IC_AW 12) it goes to 8, and the display build, placed for 100 MHz, goes from a median of 73.6 MHz (best 79.0)
to 83.2 (best 86.3); placed for 81 MHz, 13 of 16 seeds pass, the best at 89.3. It costs few cycles: over the
28 suite programs that finish quickly in simulation, +0.07% in the median and +1.4% in all, the most fact
(+14%) and multab (+8%), which call the boot ROM's output routines often: in a 4K word cache the ROM
(0x0000-0x0FFF) shares lines with a program's first 4K words. A 2K word cache would cost 13% in the median.
At 81 MHz all 68 programs on the board pass through the loader, and the 58 of the suite in simulation.
34 of 46 block RAMs with the display.

The default clock is now 81 MHz (27 x 3, MHZ=81), the SDRAM at half that, 40.5 MHz; MHZ=72 builds the
previous 72 MHz (27 x 8 / 3, SDRAM 36 MHz). Before the 4K word instruction cache, 81 MHz was reached by few
seeds (2 of 31). The limiting path is still the data cache's tag compare through wait
and the next PC to the instruction cache's address. More speed needs the CPU to take a miss a cycle
later (assume a hit; a registered freeze for a miss): timing mock-ups give about 92 MHz (median, and
before the new fanout delays; with them, 25/11/2026: about 87 MHz with the 8K word instruction cache, and
about 95 with the 4K, when jumps to an ALU result also redirect the fetch a cycle later). A fetch stage adds nothing to that and costs a cycle a taken jump.
The 2-way instruction cache (05/12/2026; ../../doc/benchmarks.md): the same 4K words in two ways of 2K, each
way's data and tags read at once and the hit's word chosen after the compare. Placed for 81 MHz, 16 seeds:
median 82.5 MHz, 9 seeds meeting 81 (best 85.9); the direct mapped cache built the same day (SYSPARAMS="-set
IC_WAYS 1"): median 80.5, 6 meeting 81 (best 86.6). 35 block RAMs, 4194 LUT4.
build_sys.sh places and routes with 16 seeds at once and keeps the fastest that meets the clock (SEEDS,
ALLOW_FAIL for experiments); a seed now and then fails to route, and is ignored.

Two more findings:
- The data cache's tags in distributed RAM (DC_TAG_LUTRAM) were thought to fail on the board; that was the
  untimed paths too. Timed properly they pass (6 programs at 72 MHz, 8 at 81) but are no faster (81.3 MHz
  at best, median 77.2): block RAM tags stay.
- The read window must be measured with bursts: a single read leaves its word on the bus, so a late
  capture looks right; in a burst the next word follows a cycle later. sdram_test has a burst mode
  (BURST=1), with every other word inverted so that almost every bit changes between words. In SDRAM
  cycles after the READ: at 40.5 MHz 1.5 wrong, 2.0 and 2.5 right, 3.0 the next word; at 36 MHz
  the same; at 54 MHz 2.0 wrong and 3.0 the next word (only 2.5 would do, which ratio 1 can't
  capture, so a cached system needs ratio 2). A quarter cycle later SDRAM clock (SCLK_PH 3) moves the
  window a quarter later; a quarter earlier (SCLK_PH 1) fails at every capture. The capture used is
  2.5 cycles. The SDRAM model's clock delay is now 4 ns (T_CLK), which matches all of these.

## Display

`./build_sys.sh loader` includes the display since 01/12/2026 (build directory `build/loader`; it was
`VIDEO=1`, in `build/loader.vid`, from 24/11/2026; `VIDEO=0` now leaves it out, in `build/loader.novid`): the display
(`../../system/hardware/opc7_video.v`): 512 x 256 monochrome, the frame in 8 block RAMs, reached by IN and OUT. A
Digilent Pmod VGA is driven by five header pins (`tn20k_video.cst`), each colour's four inputs tied
together (its inputs are buffered):

| Signal | Pin | Header position |
|---|---|---|
| R | 27 | left side (USB at the top), 8th down |
| G | 28 | 9th |
| HS | 25 | 10th |
| VS | 26 | 11th |
| B | 29 | 12th |

They are 3.3 V (bank 5) and otherwise used only by the LCD connector, which must be empty. Power the
Pmod from a 3V3 pin. The main mode is 1024 x 768 at 60 Hz, each frame pixel 2 x 3, from a 64.8 MHz pixel
clock (27 x 12 / 5, from the second PLL; 65 MHz is the standard's, 0.3% more): the display's own clock
domain, with the frame in dual clock block RAM. VMODE=0 is 800 x 600 at 56 Hz (the system clock / 2, so
at 72 MHz no second clock; at 81 it would need a PLL setting of its own); it has not been tried on the board.

With it: 42 of 46 block RAMs, both PLLs, 2922 LUT4; 15 of 16 seeds route, with the system clock at
74.7-81.3 MHz (72 needed) and the display's at 179 or more (64.8 needed). With the 4K word instruction
cache at 81 MHz (25/11/2026): 34 block RAMs, 2941 LUT4, the system clock at 89.3 MHz in the seed kept. With the
64-entry UART FIFOs, the interrupt controller and the timers (26/11/2026): 34 block RAMs, 3663 LUT4, 92.7 MHz.

Text (24/11/2026): the boot ROM has text routines and a character set (`../../system/firmware/opc7sys_screen.s`,
`opc7sys_font.s`), used from BCPL through the streams in `../../software`. With them in the ROM the build
has 2892 LUT4 and 79.2 MHz on the system clock; streamtest, viddemo, frametest and five other programs pass on
the board, and the demo's picture is right on the monitor.

The loader's screen (25/11/2026): with the display, everything the loader prints or echoes goes to the
screen as well as the UART, except the records a program is sent in, with a blinking cursor (control bit
1; a cell inverted by the hardware at the position in the cursor register, 16 frames on and 16 off). The
loader clears the screen at reset. Programs' output goes where they send it, the UART by default. The
loader now has a stack and a variable in the top 256 words of memory (0xFFF00-0xFFFFF), and a program's
stack starts below them, at 0xFFEFF. This build has 42 of 46 block RAMs, and 79.05 MHz on the system clock
and 181 MHz on the display's. Eight programs through the loader pass on the board: frametest, streamtest,
fact, comptest, mrsort, sudoku, des and viddemo. The loader's screen, cursor and scrolling are right on
the monitor.

Speed (25/11/2026, 72 MHz; `../../software/screenspeed.b`). Cycles from simulation; the board, timed by the
host over 500 repetitions, agrees within 1.2%:

| Operation | Cycles | Time |
|---|---|---|
| character, the ROM's wrch | 149 | 2.1 us |
| character, the SCREEN: stream | 392 | 5.4 us |
| character, the NIL: stream (the streams' own cost) | 252 | 3.5 us |
| scroll | 20,680 | 0.29 ms |
| clear | 20,670 | 0.29 ms |
| line of 64 characters through SCREEN:, with its scroll | 46,060 | 0.64 ms |
| writef line through SCREEN:, with its scroll | 37,100 | 0.52 ms |
| plot | 402 | 5.6 us |
| drawline, 200 pixels | 97,800 | 1.4 ms |

A program showing what arrives at the UART on the scrolling screen, sent about 20,000 characters without a
pause at 115200: nothing lost with lines of 3 characters or more; with 2, 1 and 0 characters a line 80%,
57% and 30% were received. A scroll takes 3.3 character times, so only a flood of nearly empty lines
loses any. With the RX FIFO at 64 entries (26/11/2026, at 81 MHz) a burst of up to about 95 empty lines arrives
whole, against about 24 with 16 entries; a flood loses as before (96%, 65% and 33% received at 81 MHz).

On the board (24/11/2026): frametest passes, and six other programs; the test pattern (vidpat) is
complete and steady on a Siemens C384FA-M (native 1024 x 768), every edge of the border visible. On a
Hanns-G it works too, with the picture slightly up and left until the monitor is adjusted.

## First hardware test: hello and echo

Once on the Linux machine:

    sudo usermod -aG dialout $USER      # then log out and in: the serial port needs the dialout group

openFPGALoader's udev rules are already installed. In a VM, connect the board's USB device to the guest.

1. Find the board: `openFPGALoader --scan-usb` and `ls /dev/ttyUSB*`. The USB bridge shows two
   serial ports: the first is the JTAG channel (openFPGALoader takes it over while loading), the
   second (`/dev/ttyUSB1`) is the UART.
2. Open a terminal on it and leave it running (Ctrl-] quits):

       python3 -m serial.tools.miniterm --eol LF /dev/ttyUSB1 115200

3. In another shell, load the hello bitstream into the FPGA's SRAM (it is lost at power off; add `-f` to
   write the flash instead):

       openFPGALoader -b tangnano20k build/hello/tn20k_sys.fs

   The program runs at once, probably before the terminal sees it, so press S1: each press prints
   `Hello World!` again, and LED5 lights when it has finished. (With the boot loader, since
   22/11/2026, the bitstream starts at the loader's prompt instead: type `g` to run the program,
   and S1 returns to the prompt.)
4. Load `build/echo/tn20k_sys.fs` the same way and press S1: it prints a banner and echoes what you
   type, with Return as a new line, until you type `.`; then it prints `Bye` and LED5 lights.

A reset does not reload the RAM, so the program runs again from the RAM it left;
`SIMARGS=+resets=2 ../../system/sysrun.sh hello` checks that in simulation (both programs pass).

| What you see | Likely cause |
|---|---|
| LED5 does not light | clock, PLL or reset: the CPU is not running the program |
| LED5 lights but no text | UART pins (try 69 and 70 swapped in `tn20k_sys.cst`) or the wrong serial port |
| Garbled text | baud rate: the UART divides 54 MHz by 469 (115139 baud) |
| Text but echo ignores typing | the RX pin (70) |

## Results

13/11/2026, both bitstreams built from commit 05983a4 (opc7hpcpu with mulstep and divstep, the
current syslib) on a Tang Nano 20K, its USB bridge reporting itself as a Sipeed "USB Debugger"
(FT2232, 0403:6010), through a USB hub to a Linux VM:

- JTAG: openFPGALoader finds the GW2A(R)-18(C), idcode 0x81b, at 6 MHz.
- hello: printed `Hello World!` straight after loading; each press of S1 printed it again and LED5
  lit. That checks the PLL clock, the UART's TX pin (69) and baud rate, S1 (88) and the halt LED.
- echo: after a reload, the banner, then `a`, `b`, `c` echoed as they were sent (about 0.15 s each,
  sent by a script), Return as a new line and `.` as `Bye`. That checks the RX pin (70) and the
  receive path (`rdch` through `__sys_rdch`).
- Timing: the routed design meets 54 MHz with room to spare (85 MHz in nextpnr; the first, lower
  figure in build_sys.sh's output is the estimate before routing).

Notes:
- The board's flash held a LiteX demo SoC: opening the port before loading showed its boot messages
  and `litex>` prompt. Loading to SRAM leaves the flash alone, so the demo returns at power off.
- Two programs reading the port at once (a terminal and a logger) each get some of the bytes.
- Typing in minicom gave no echo, though the same characters sent by a script were echoed, so
  python3 -m serial.tools.miniterm (step 2) is the terminal to use.

### The boot loader, 22/11/2026

The loader bitstream (`build_sys.sh loader`, 87 MHz routed against 54 MHz) on the same board, programs
sent by sysload.py and checked against the emulator's output by sysboard.sh:

- Loading: about 5.5 s for hello's 3175 words (records of 32 words, each echoed and acknowledged,
  then the sum of the whole range checked); a run again, by the zero byte at 9600 baud, needs no S1.
- 37 of the 48 programs tried pass, among them apfel, des, epr163, fft16, mrsort, randtest and echo
  (its input sent through the loader).
- The other 11 need more memory than 16K words gives them with the BCPL start-up's layout: eval, ex7,
  enig, enigma-m3, hornsat, Leval and the sorts heapsort, heapqsort, mrsort2, nqsort and pesort.
  They print nothing, stop early, or start again when their stack frames run into the ROM or the
  heap lands on them. In simulation, with 1M words, all of them pass.
- aes128, aes256 and reedsolomon failed at first, reading words they never set (in aes, a vector
  left by the previous program turned tracing on): sysload.py now zeroes all of the RAM before
  loading, and all three pass.

### The SDRAM system, 22/11/2026

The loader bitstream with the RAM in SDRAM (8 block RAMs, for the ROM; 81 MHz routed against 54 MHz):

- 28 of the 48 programs run (sysboard.sh, then stopped), and all 28 pass. Among them are eval, ex7,
  enig, enigma-m3, heapsort and heapqsort, which need more than the block RAM system's 16K words,
  and aes128 and aes256. heapqsort runs silently for over 15 s while it sorts (110 s in all), so
  sysboard.sh now waits 30 s of quiet before it ends a run.
- In simulation (`SDRAM=1 ../../system/sysrun.sh`), with the SDRAM model: hello, fact, writefmt,
  cmptest and echo; hello loaded through the loader (`LOAD=1`); and a break during fact followed by a
  correct second run. The model reported no timing errors.

### The SDRAM at half the CPU's clock, 23/11/2026

The controller runs on the system clock with a clock enable: `RATIO` 2 puts the SDRAM at half the
CPU's clock, in one clock domain, its timing worked out from the clock (`CLK_KHZ`). The SDRAM clock
then comes from the ODDR as a pattern, its rising edge `SCLK_PH` half system cycles after each
command is set (default `RATIO`: the inverted clock's phase). `MHZ` (54, 81, 94.5, 99, 108) and
`RATIO` choose the build in `build_sys.sh` and `sdram_test/build.sh`.

- The bring-up test at 108 MHz, ratio 2 (the SDRAM at 54): 107 passes over all 2M words, no errors
  at 2.5, 3, 3.5 and 4 SDRAM cycles, errors at 2: the same window as at 54 MHz, ratio 1. It routes
  at 153 MHz (its report printer is pipelined).
- The system at 108 MHz, ratio 2 routes at 85 MHz, so it fails timing: that is the CPU's limit
  (yosys and nextpnr don't work harder for a harder target: at 54 MHz it routed at 87-89 MHz).
- So the default is now 81 MHz (27 x 3; 80 can't be made from 27 within the PLL's limits) with the
  SDRAM at 40.5: the system routes at 86 MHz. The UART divider is 703 (115200 baud within 0.02%).
- The window at 40.5 MHz (about 60 passes over all 2M words each): wrong at 1 and 1.5 SDRAM cycles
  after the READ, right at 2, 2.5, 3, 3.5 and 4. So the data is valid from 37-49 ns after the READ
  (at 54 MHz, 37-46 ns: the delay is fixed in ns). The SDRAM holds it until at least about 67 ns
  (tOH after its next edge, with the clock delay). The capture is at 2.5 cycles (62 ns, CAP_T 5): a
  capture at 3 (74 ns) may only work because the bus keeps its last value. The same reasoning says
  2.5 cycles would also be the better point at 54 MHz, but with ratio 1 that needs a capture on
  clk's falling edge, so 54 MHz keeps 3. build_sys.sh takes the capture from its table (sdram_cap)
  and refuses a clock with no measured capture unless CAP_T is given.
- On the board at 81 MHz (40.5 MHz SDRAM, capture 2.5): 30 programs through the loader, all passing
  (the run was then stopped), heapqsort, eval, ex7, enig and heapsort among them.
- In simulation at both ratios, and at 81 MHz: hello, fact, cmptest and echo, with no model errors. The 54 MHz
  system on the board after the change: hello, fact, eval, heapsort and aes128 pass.

### The open-page SDRAM controller, 06/12/2026

`sys_tb.v`'s `+memstats` showed where the time went (BASIC's ClockSP5 loops, CG, the board's configuration in
simulation): about 28% of all cycles were stores waiting for the 4 word write buffer, each word a closed-page
access of about 6 SDRAM cycles. So:
- `sdram_ctrl.v` is open-page: each bank keeps its last row open, and a write to an open row is one WRITE
  from idle, a single SDRAM cycle. Another row in a bank precharges it and activates the row once the bank's
  timer allows (tRAS and tRC from its ACTIVATE, tWR from its last WRITE); a refresh precharges all banks
  first. The bank is now the word address's bits 9:8, so each 256 words (a row) is in the next bank: code,
  globals, heap and stack keep rows open in different banks. `sdram_model.v` stores its words in the same
  order (so `ram.hex` loads straight in) and now also checks tWR before a PRECHARGE, and a WRITE while
  read data is on the bus.
- `opc7_memsys.v`: the arbiter keeps to the write buffer while it has more, so writes go back to back, a
  word an SDRAM cycle; and the buffer is 8 words (2% fewer cycles than 4 in these loops).
- In simulation (cycles, the procedure call and integer REPEAT loops): 19.1M and 20.1M before; 16.3M and
  17.6M open-page; 15.0M and 15.8M with back-to-back writes and the bank timers; 14.7M and 15.4M with 8 words.
- Checked: sysall 59/59 in the SDRAM configuration (81 MHz, ratio 2), both compilers; hello and fact in
  Icarus with no model errors. Verilator's runs report "WRITE data not driven" (before the change too): an
  artefact of its delay handling, not in Icarus. 54 MHz at ratio 1 with caches fails before and after (its
  capture can't be at 2.5 cycles, as above).
- Built: 81.49 MHz (16 seeds, 75.3-81.5; 85.2 for the last build before): the critical path is the
  instruction cache's tag to the CPU's operand address, as before, not the new logic.
- The drop, by builds with one change each (16 seeds; median, best, seeds meeting 81): before 80.0, 85.2, 5;
  the 8 word buffer alone 83.0, 88.2, 10; open page and back-to-back writes alone 82.7, 87.3, 15; both 79.2,
  81.5, 3 (the same again in a clean copy: the builds are deterministic). Neither change costs Fmax by
  itself: the cache-to-CPU path sits near 81 MHz, and the placement of the combination fell badly. So the
  buffer is back to 4 words: 87.27 MHz; on the board 7 programs pass, ClockSP5 164.0 (170.1 with 8). The
  lasting fix is the CPU taking a miss a cycle later (above).
- On the board: sysboard 77 pass with both compilers (13 skipped; basic needs a longer limit, now its
  default). ClockSP5 average 141.6 -> 170.1 MHz (procedure call 73.8 -> 110.7); RSelpBM 9.55 -> 7.63 s;
  RStextBM 0.33 -> 0.27 s.

### Taking a cache miss a cycle later: timing mock-ups, 06/12/2026 (deferred to OPC7's successor, 31/12/2026: doc/opc-next.md)

The idea (above): the caches answer every access as a hit and report a miss a cycle later from a register;
the CPU replays (a wrong instruction word is cancelled as it enters EA and fetched again; a load whose data
was wrong holds in EX until the fill gives the word; a store, in or out right after a load waits a cycle, so
that it can't reach the write buffer before the load's fill), the 2-way instruction cache predicts its way
(a bit stored with the tags, so read with them), and a jump taken in EX redirects the fetch a cycle later.
Mock-ups (functionally wrong, the paths cut by registers: the CPU's iwait and dwait, EX's redirect, the way
chosen by a tag RAM output bit, the MRU update) built with 16 seeds each, the clock MHz:

| Build | Median | Slowest | Best | Seeds >= 81 |
|---|---|---|---|---|
| 36dfc24, as it is | 82.7 | 79.3 | 87.3 | 15 |
| mock-up, prediction read through the fetch address (a mistake) | 74.4 | 67.2 | 78.0 | 0 |
| prediction from the tag RAM | 83.6 | 76.6 | 87.9 | 12 |
| and the MRU update registered | 86.2 | 80.0 | 91.3 | 15 |
| the same, direct mapped instruction cache | 88.6 | 84.5 | 92.3 | 16 |
| 2-way, with the SDRAM controller's path fixed (below) | 85.0 | 76.2 | 93.0 | 12 |
| direct mapped, the same | 88.4 | 85.4 | 94.1 | 16 |

- With the misses cut, the limit is the instruction word: the cache's block RAM output (2.26 ns), the 2-way
  multiplexer (about 1.5 ns) and some 7 LUTs of the CPU's FD decode (EA's control, a stage ahead). The
  earlier estimate of about 95 MHz (25/11, direct mapped, a smaller CPU and ROM) doesn't hold now.
- Direct mapped, the next limit was the SDRAM controller: the write buffer's head (distributed RAM), then
  the open-row table (distributed RAM) by its bank, the row compare, into the state and dq_out's enable.
  Fixed by a registered head word (loaded a cycle ahead, or straight from a push into the head's slot) and
  the table in flip-flops (`ram_style = "logic"`): no cycles lost (the same count in simulation). In the
  design as it is, it isn't critical: built with the fix, median 79.2, best 84.2 (the placement moved), so
  it waits for the late miss.
- The PLL's next clock above 81 is 94.5 MHz (90 could be added: 27 x 10 / 3); no median reaches either.
  So on the Tang Nano the late miss would buy margin, not a faster clock, for a fair amount of CPU and cache
  work: parked for the ECP5, where a direct mapped or larger instruction cache with it could run faster.
  Meanwhile: check the seed spread of each build, and back out changes that place badly.

### Data cache collisions and a 2-way data cache, 06/12/2026 (for the ECP5)

`sys_tb.v`'s `+memstats` now also counts each cache's fills, those of the line after its last fill, and the
cycles spent filling; `+dfills` writes each data fill's address and the PC in EX to `dfills.txt`. A fill
costs about 34 cycles. In ClockSP5's procedure call loop (BASIC, CG) 14% of the cycles were data fills,
62,000 of them, almost none sequential: two pairs of words 0 modulo 4K words apart taking each other's line
on every call (global 16, `longjump`, which `callproc` loads, against a word in BASIC's first heap block;
and two words 0x3000 apart in BASIC's `mem`, used by `findentry` and `execute`). The integer loop's
instruction fills were 11% (two thirds of them the next line: a next-line prefetch could save some 5%
there); sphere7 and dragoncurves hardly miss at all.

`opc7hsys.v`'s DC_WAYS (default 1; `sysrun.sh DCWAYS=2`, `build_sys.sh SYSPARAMS="-set DC_WAYS 2"`) makes
the data cache 2-way. The procedure call loop: 15.0M -> 12.7M cycles (-15%, 244 data fills); the integer
loop -0.4%, sphere7 and dragoncurves the same. sysall 59/59 with both compilers and basic pass. But built
(16 seeds): median 77.5 MHz, best 82.6, 4 seeds meeting 81 (now 82.7, 87.3, 15), the data cache's tag
compare choosing the load's word and the wait; 43 block RAMs. So it stays direct mapped on the Tang Nano;
on the ECP5, with the late miss above, a 2-way data cache is the way to remove such collisions. A fix in
BASIC's layout (padding a getvec) was left alone: the next change to BASIC or the library would move them.


### Cache misses on long programs, SDRAM ratio 1, hashed sets, 08/12/2026

Measured in simulation (`sys_tb.v +memstats`, CG, 81 MHz, BASIC's start-up subtracted) to decide whether
the SDRAM should run at the CPU's clock (ratio 1). BASIC ran ClockSP5's loops with fixed counts, one
RStextBM pass, RSelpBM with `N%=30` and `3d.bas` with every 8th column; with the BCPL suite (59 programs):

| Workload | Cycles, ratio 2 | Ratio 1 saves | I waits | D waits | Hashed sets save |
|---|---|---|---|---|---|
| ClockSP5 REPEAT loops | 6.3M each | 9% | 21% | 3% | 13-15% |
| ClockSP5 FOR loops | 0.9M each | 2-3% | 2% | 3% | -2% |
| ClockSP5 trig/log | 12.9M | 3% | 4% | 2% | 0.5% |
| ClockSP5 string | 4.7M | 4.5% | 4% | 7% | 1% |
| ClockSP5 procedure call | 3.2M | 8.5% | 0.4% | 21% | 17% |
| ClockSP5 GOSUB | 1.6M | 4.4% | 7% | 2% | 5% |
| RStextBM, one pass | 47M | 13% | 16% | 16% | 7% |
| RSelpBM, `N%=30` | 63M | 6% | 8% | 5% | -1% |
| `3d.bas` | 108M | 5% | 9% | 4% | 1% |
| All BASIC | | 6.8% | | | 2.4% |
| BCPL suite | 202M | 1.5% | | | -0.5% |

The misses are mostly collisions, not size. `C%=B%+C%` runs BASIC's `varref`, `intexpr` and
`doassign`, 0x1000 words apart: three lines in one 2-way set, refilled about 14 times an iteration.
RStextBM's hottest data lines, 0x0b890, 0xfb890 and 0x4a890 (statics, stack, BASIC's memory), share one
direct-mapped line. RStextBM's code is also larger than the cache: 829 lines (6,600 words) against 4K
words. `sys_tb.v`'s `+ifills` writes each instruction fill's address and the PC in EX to `ifills.txt`.

`opc7_cache.v`'s HASH (an experiment, default 0; `sysrun.sh ICHASH=1 DCHASH=1`, opc7hsys.v IC_HASH,
DC_HASH) makes a line's set its index bits XOR the tag's bits, so code or data a way's size apart goes to
different sets. It cures the collisions above but makes others (cmp32test -12%, divmod -7%), and adds an
XOR to the cache's address path, which is timing-critical; not synthesised. Off, the simulation is
cycle-identical to before.

Ratio 1 is worth about 7% on BASIC and 1.5% on BCPL: small against the board work it needs (capture of
the SDRAM's data mid-cycle, a burst test at 81/81). More cache or more ways, on the ECP5, would do more.

### Placement, and the 2-way data cache again, 19/12/2026

With the CPU's waits only holding registers and the write buffer's push registered (c176451, 61b6db8),
the system builds at a median of 83.9 MHz (16 seeds; 81.7 on 17/12), the best 88.6, 14 meeting 81; on the
board 77 programs pass, none fail, and BASIC's test session passes. In every seed the slowest path is the
instruction cache's tag (block RAM, 2.26 ns) through the hit and the wait to EA's registers (most at their
synchronous resets, which yosys uses to clear fields and which take priority over the enable); the logic
is 6.7-7.2 ns, the routing 4.4-5.6 ns, and the seeds differ in the routing.

`region.py` (`build_sys.sh`'s `REGION`) keeps the CPU's, the caches' and the memory system's flip-flops and
RAMs in the box of columns 1-36 and rows 1-31, with block RAM rows 9 and 27 (24 sites, for the caches' 19;
a box to column 30, 20 sites, could not be placed). With it: a median of 86.4 MHz, the best 88.9, the
worst 82.7, all 16 meeting 81. The best seeds are no faster, but the slow ones are gone. `REGION=1`
builds with the box, and `REGION=both` runs each seed both ways (32 runs at once, about 4 GB) and keeps the
fastest. That was the default until 21/12/2026: the box no longer makes a difference (the end of this file's
section on the multiply/divide unit).

The 2-way data cache (`DC_WAYS` 2) was tried again, as on the ULX3S two ways of 4K did as well as 8K. In
simulation it saves 4.2% of the cycles (the 59 programs' geometric mean; kperms 21%), but it builds at a
median of 77.3 MHz with no seed meeting 81, and 75.5 with the box: its second tag compare lengthens the
hit and the wait, a path of logic that placement doesn't shorten. The data cache stays direct mapped.

Two more trials, the same day. Registering the instruction cache's LRU update (written a cycle later, with
a bypass: cycle-identical in simulation, the random cache test passing) took its RAM's write enable off
the path, but yosys then mapped the tag-to-EA path into more LUTs (7.7 ns of logic against 6.4-6.9): a
median of 79.6 MHz, so it was dropped. The tags in distributed RAM (`IC_TAG_LUTRAM`, `DC_TAG_LUTRAM`) gave
about 65 MHz: the Tang Nano's block RAM is fast (2.26 ns), and the read moves onto the fetch address's
path. And `synth_gowin`'s options, 16 seeds each with and without the box (median and best with it;
without it):

| options | with the box | without |
|---|---|---|
| `-nowidelut` (the default) | 86.4, 88.9 | 83.9, 88.6 |
| wide LUTs | 83.3, 86.7 | 83.8, 89.0 |
| `-nowidelut -nodffe` (1250 more LUTs) | 84.0, 86.6 | 85.0, 87.1 |
| `-nowidelut -noalu` | 49.4, 52.2 | 49.2, 52.6 |

So `-nowidelut` stays (and the box did, until 21/12/2026). A higher median needs less logic between the tag and EA's registers,
and with the logic this close to the clock each change must be measured over all the seeds.


### The multiply/divide unit, and two path fixes (20/12/2026)

The system's multiply/divide unit (`opc7_mdc.v`, I/O 0x90-0x9F, four of the 48 18 x 18 multipliers) first
cost the Tang Nano about 5 MHz, even kept as a hierarchy of its own (`keep_hierarchy`; built flat, about
13): a median of 79 MHz, 6 of 16 seeds meeting 81. Taking mulstep and divstep out of OPC7, which the unit
replaces, seemed to restore it (28 of 32 runs), but that build was a lucky mapping: the final source, the
same logic written without the unused select bits, gave a median of 78.6 and 4 of 32. The slowest paths
ended at EA's register fields, which yosys made into flip-flops with a synchronous reset (a field zeroed
on a condition); as reset overrides the enable on Gowin, the fetch's take signal, from the tag compare,
reached the reset pins as well. Registering plain copies and 1-bit flags instead (`ea_es_q` etc.), and
AND masks for two MEM fields, took them off; then the LUT mapping for delay (`../abc9_delay.scr`, now the
default: yosys's ABC9 mapping without area recovery, which otherwise lets every path grow to the longest's
delay). 16 runs each, with the box and without (median, worst, meeting 81):

| build | with the box | without |
|---|---|---|
| no unit (19/12) | 86.4, 82.7, 16 | 83.9, -, 14 |
| unit, mulstep/divstep out | 78.4, 74.3, 1 | 78.7, 75.9, 3 |
| + the EA and MEM fields | 84.4, 79.0, 12 | 86.6, 81.8, 16 |
| + delay mapping (default) | 87.5, 84.0, 16 | 88.2, 80.5, 15 |

The last uses 6443 LUT4s (31%, against 5982 with yosys's own mapping) and 2511 DFFs; its best run is 94.1
MHz. On the board, from the loader: 78 programs pass, `int2test` fails (it needs the simulation's GPIO
loop), 15 skipped; BASIC's test session passes. Programs on the SD card built before 20/12/2026 use
mulstep and divstep and must be rebuilt.

**The box again (21/12/2026).** With those changes the slowest path no longer nearly always starts at a cache's
tag: in many runs it is the write buffer's, to the SDRAM's pins. So the box was measured again, on this design
and on two altered ones (worst, median, best, and the runs meeting 81 MHz):

| design | seeds each way | with the box | without |
|---|---|---|---|
| this one | 48 | 81.8, 87.5, 92.1, 48 | 80.5, 88.0, 94.1, 46 |
| an 8-word write buffer (`WB_DEPTH` 8) | 16 | 80.0, 85.8, 90.7, 15 | 79.6, 85.0, 89.0, 15 |
| without the unit (`MDC` 0) | 16 | 82.0, 87.0, 92.2, 16 | 82.7, 87.5, 89.5, 16 |

The differences are within the seeds' spread, so `build_sys.sh` now runs 16 seeds without the box
(`REGION=0`). If a later design's median falls, try `REGION=both` again. The ULX3S's box wasn't measured again.
