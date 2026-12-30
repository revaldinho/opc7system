// opc7sys.h - header for BCPL programs using the OPC7 system's streams, display and I/O (24/11/2026):
// GET "opc7sys" after GET "libhdr". sysrun.sh links such programs with streams.b, devices.b and fat.b.
// Call initstreams() first, at the start of start(); then wrch, writef, rdch... use the selected
// streams, the console (CON:) to begin with.
// Streams are found by name, as in standard BCPL: findinput("CON:"), findoutput("CON:" "UART:" "SCREEN:"
// "BOTH:" or "NIL:"), or "SD:path" for a file, then selectinput or selectoutput. CON: (selected at
// first) is the console: the UART, and the screen too under the CLI; the others write just those;
// input() and output() give the selected ones (streams.b, devices.b). A name not
// known gives 0. Globals 240-299 are used here: a program's own start at ug2.
// The ROM's calls are the jump block's (../doc/jumpblock.md; their slots in opc7sys_slots.h):
// callrom(slot, a, b, c, d, e) with up to five arguments, or sys(Sys_ext, slot, a) with one or none;
// the result is the call's r1, and callr2() and callr3() give its r2 and r3 (after callrom only).
GET "opc7sys_slots"
MANIFEST {
  ug2 = 300
  Sys_ext = 68
  jb_r2 = #xFFF04; jb_r3 = #xFFF05            // callrom's copies of r2 and r3
  // I/O ports
  io_uartst = #x00; io_uartdata = #x01; io_gpioin = #x10; io_gpioout = #x11; io_gpiodir = #x12
  io_cache = #x30; io_vidctl = #x40; io_cursor = #x41
  io_int2 = #x33                              // bit 0: the CPU's int_b[1] enabled; bit 1 wanted (source 8)
  io_memprot = #x32                           // bit 0 WP: stores to #x0-#x1FFF (the tables) ignored; bit 1 one was
  io_intpend = #x50; io_intmask = #x51; io_intwhich = #x52   // the interrupt controller
  io_cycles = #x60; io_clock = #x61                           // cycles since reset; the clock in kHz
  io_t1period = #x64; io_t1count = #x65; io_t1ctl = #x66; io_t2period = #x68; io_t2count = #x69; io_t2ctl = #x6A
  int_uartrx = 0; int_timer1 = 1; int_timer2 = 2; int_uarttx = 3; int_ps2 = 4   // its sources
  int_line2 = 8                               // KL SET INTERRUPT's source for the CPU's int_b[1]
  io_mdcst = #x9F                             // the multiply/divide unit: #x4D44 in its top half if it is there
  io_ps2st = #x70; io_ps2data = #x71          // the PS/2 receiver (the ROM's: read keys by KM or CON)
  sys_ticks = #xFFF01                         // milliseconds since reset (the ROM's 1 kHz tick)
  cli_run = #xFFF06                           // not 0 while the CLI runs a program (its end returns there)
  cli_cwd = #xFFF25; cli_line = #xFFF26       // then the CLI's current directory and the command's line (05/12/2026)
  plat_opc7sys = #x700                        // sys(Sys_platform) on this system (opc7sys_plat.s)
  io_frame = #x1000; io_frameb = #x4000       // the frame: 4096 words, 16 a line; 16384 bytes, 64 a line
  vid_blank = #x80000000                      // in io_vidctl: vertical blanking
  scr_w = 512; scr_h = 256; txt_w = 64; txt_h = 32
}
GLOBAL {
  initstreams: 240    // ()                    take over wrch and rdch, the UART selected
  initdevices: 241    // ()                    (called by initstreams) devices.b's devices
  adddevice: 242      // (name, rdfn, wrfn)    ch := rdfn(scb), wrfn(scb, ch); 0 if it can't
  inw: 243            // (port)
  outw: 244           // (port, value)
  outblk: 245         // (port, vec, n)        n words to ports port, port+1, ...
  inblk: 246          // (port, vec, n)
  fillports: 247      // (port, value, n)
  scrclear: 248       // ()
  scrdraw: 249        // (ch, col, row)        any of 256 characters, the cursor left alone
  scrscroll: 250      // ()                    up a text line
  scrcolours: 251     // (fg, bg, border)      each 0-7: 4 red, 2 green, 1 blue
  plot: 252           // (x, y, on)            0-511, 0-255 (others ignored); on 0 clear, 2 invert, 4 the pen, 5 nothing, else set
  drawline: 253       // (x0, y0, x1, y1, on)
  scrgoto: 254        // (col, row)            the text cursor
  scrcursor: 255      // (on)                  show it or not
  point: 256          // (x, y)                1 if the pixel is set, else 0
  callrom: 257        // (slot, a, b, c, d, e) a jump block call, its arguments in r1-r5
  callr2: 258         // ()                    the last callrom's r2
  callr3: 259         // ()                    and r3
  // the SD card's FAT filesystem (fat.b; streams: findinput("SD:dir/name"), findoutput, findupdate)
  fatmount: 260       // ()                    TRUE, or FALSE (fatresult2 says why)
  fatopen: 261        // (path)                a handle for a file or directory, or 0
  fatrdch: 262        // (h)                   its next byte, or endstreamch
  fatread: 263        // (h, v, n)             up to n bytes into v%0...: how many
  fatsize: 264        // (h)                   a file's size in bytes
  fatclose: 265       // (h)
  fatdir: 266         // (path, fn)            fn(name, attr, size) for each entry: how many, or -1
  fatinfo: 267        // ()                    16 or 32 when mounted, else 0
  fatresult2: 268     //                       why the last FAT call failed: fe_...
  adddevopen: 269     // (name, openfn)        a device of files: openfn(path, write) gives a new stream or 0
  fatcreate: 270      // (path)                a handle for writing the file from its start, or 0
  fatwrch: 271        // (h, ch)               TRUE, or FALSE
  fatwrite: 272       // (h, v, n)             n bytes from v%0...: how many were written
  fatdelete: 273      // (path)                TRUE, or FALSE
  maxvec: 274         // ()                    the largest upb getvec would give now (heap.b)
  heapfree: 275       // ()                    the heap's free words
  fillrect: 276       // (x, y, w, h, on)      as plot's on (05/12/2026: on 4 the pen, 5 nothing)
  filltri: 277        // (v, on)               the triangle v!0, v!1 ... v!5 (x0, y0, x1, y1, x2, y2)
  setpen: 278         // (colour, action)      for on 4: BBC BASIC's GCOL actions (0 store, 1 OR, 2 AND, 3 EOR, 4 invert)
  scrsetmode: 279     // (mode)                TRUE, the screen cleared; FALSE: not a mode this build has
  scrgetmode: 280     // ()                    the mode
  scrmodeinfo: 281    // (mode, v)             TRUE and v!0, v!1, v!2 its width, height, bits a pixel; or FALSE
  fatupdate: 282      // (path)                a handle for reading and writing an existing file, or 0
  fatseek: 283        // (h, pos)              the next byte's place (at most the size): TRUE, or FALSE
  fatmkdir: 284       // (path)                a new directory: TRUE, or FALSE (07/12/2026)
  fatrename: 285      // (from, to)            renamed or moved: TRUE, or FALSE
  // reals on the multiply/divide unit (../system/firmware/opc7sys_real.s: only in a program with a line
  // "// sysrun-asm: opc7sys_real"; 21/12/2026): 0, or 1 if the result is too big. r is not an operand
  realadd: 286        // (a, b, r, neg)        r!0, r!1 := a + b, or a - b if neg is 1
  realmul: 287        // (a, b, r)             a * b
  realdiv: 288        // (a, b, r)             a / b (b not 0)
  realint: 289        // (n, r)                the integer n
  realsqr: 290        // (a, r)                the square root of a (a > 0)
  realnorm: 291       // (hi, lo, r)           the 64-bit unsigned integer hi, lo (23/12/2026)
  // the ULX3S's calendar clock (devices.b, 30/12/2026): FALSE where there is none (the Tang Nano), or it isn't set
  rtcget: 292         // (v)                   TRUE and v!0 ... v!6 the year, month, day, hour, minute, second, weekday (0 Sunday)
  rtcset: 293         // (v)                   the clock set from v!0 ... v!5 (2000-2099): TRUE, or FALSE
}
MANIFEST {
  fe_nocard = 1; fe_nofs = 2; fe_notfound = 3; fe_read = 4; fe_full = 5; fe_badname = 6; fe_denied = 7; fe_write = 8; fe_nomem = 9; fe_exists = 10; fe_notempty = 11
}
