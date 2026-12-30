// devices.b - the OPC7 system's devices for streams.b, and its I/O and display from BCPL (24/11/2026).
// Everything goes through the boot ROM's jump block (28/11/2026: ../doc/jumpblock.md): a call with one
// argument or none by sys(Sys_ext, slot, a), with more through JB_BCPL, which puts them in r1-r5.
SECTION "DEVICES"
GET "libhdr"
GET "opc7sys"

MANIFEST { sd_h = scb_endfn + 1; sd_upb = sd_h }   // an SD: file's stream: its fat.b handle

LET callrom(slot, a, b, c, d, e) = sys(Sys_ext, JB_BCPL, slot, a, b, c, d, e)
AND callr2()                   = !jb_r2
AND callr3()                   = !jb_r3

AND inw(port)                  = sys(Sys_ext, IO_IN, port)
AND outw(port, value)          BE callrom(IO_OUT, port, value)
AND outblk(port, v, n)         BE callrom(IO_OUT_BLOCK, port, v, n)
AND inblk(port, v, n)          BE callrom(IO_IN_BLOCK, port, v, n)
AND fillports(port, value, n)  BE callrom(IO_FILL, port, value, n)

AND scrclear()                 BE sys(Sys_ext, TXT_CLEAR, 0)
AND scrdraw(ch, col, row)      BE callrom(TXT_DRAW_CHAR, ch, col, row)
AND scrscroll()                BE sys(Sys_ext, TXT_SCROLL, 0)
AND scrgoto(col, row)          BE callrom(TXT_SET_CURSOR, col, row)
AND scrcolours(fg, bg, border) BE callrom(TXT_SET_COLOURS, fg, bg, border)
AND scrcursor(on)              BE sys(Sys_ext, on -> TXT_CUR_ON, TXT_CUR_OFF, 0)

AND plot(x, y, on)             BE callrom(GRA_PLOT, x, y, on)
AND point(x, y)                = callrom(GRA_TEST, x, y)
AND drawline(x0, y0, x1, y1, on) BE callrom(GRA_LINE, x0, y0, x1, y1, on)
AND fillrect(x, y, w, h, on)   BE callrom(GRA_FILL_RECT, x, y, w, h, on)     // (05/12/2026: fills, the pen, modes)
AND filltri(v, on)             BE callrom(GRA_FILL_TRIANGLE, v, on)
AND setpen(colour, action)     BE callrom(GRA_SET_PEN, colour, action)
AND scrsetmode(mode)           = sys(Sys_ext, SCR_SET_MODE, mode) ~= 0
AND scrgetmode()               = sys(Sys_ext, SCR_GET_MODE, 0)
AND scrmodeinfo(mode, v)       = VALOF
{ v!0 := callrom(SCR_MODE_INFO, mode)
  v!1, v!2 := callr2(), callr3()
  RESULTIS v!0 ~= 0
}

// the devices (04/12/2026): CON: is the console, the syslib's sawrch and sardch (CON WRCH, to what
// CON_OUT has: the UART and any screen, after the loader's g (since 22/12/2026; the UART alone before)
// as under the CLI booted from the card; CON RDCH, the keyboard or the UART). UART:, SCREEN: and BOTH: write those outputs themselves,
// whatever CON_OUT has (through CON WRCH, BOTH: had put each character on the screen twice under the
// CLI). Reading, every device but NIL: is the console's input.
AND con_wr(scb, ch)    = sawrch(ch)
AND con_rd(scb)        = sardch()
AND uart_wr(scb, ch)   = VALOF { sys(Sys_ext, SIO_WRITE_CHAR, ch); RESULTIS TRUE }
AND screen_wr(scb, ch) = sys(Sys_ext, TXT_OUTPUT_RAW, ch)   // (keeps no registers: BCPL needn't)
AND both_wr(scb, ch)   = VALOF { screen_wr(scb, ch); RESULTIS uart_wr(scb, ch) }
AND nil_wr(scb, ch)    = TRUE
AND nil_rd(scb)        = endstreamch

// SD: files (fat.b), read, written (from the start) or updated (write = 2: findupdate's): a stream of its own
// for each, closed by endstream
AND sd_rd(scb)  = fatrdch(scb!sd_h)
AND sd_wr(scb, ch) = fatwrch(scb!sd_h, ch)
AND sd_end(scb) BE { fatclose(scb!sd_h); freevec(scb) }
AND sd_open(path, write) = VALOF
{ LET h, scb = 0, 0
  h := write = 2 -> fatupdate(path), write -> fatcreate(path), fatopen(path)   // writing: from the file's start
  UNLESS h RESULTIS 0
  IF fatsize(h) = maxint DO { fatclose(h); RESULTIS 0 }    // a directory
  scb := getvec(sd_upb)
  UNLESS scb DO { fatclose(h); RESULTIS 0 }
  FOR i = 0 TO sd_upb DO scb!i := 0
  scb!scb_id, scb!scb_type := (write = 2 -> id_inoutscb, write -> id_outscb, id_inscb), 0
  IF write DO scb!scb_wrfn := sd_wr
  UNLESS write = TRUE DO scb!scb_rdfn := sd_rd
  scb!scb_endfn := sd_end
  scb!sd_h := h
  RESULTIS scb
}

// The ULX3S's calendar clock (30/12/2026): an MCP7940N on I2C, driven from GPIO bits 28 (SCL) and 29 (SDA)
// as open-drain lines: a bit's direction set pulls its line low, cleared lets the board's pull-up raise it;
// the input bits read the lines. The Tang Nano has no clock: its lines read 0, so SCL never rises and
// rtcget and rtcset give FALSE. The registers: 0 seconds (bit 7 ST, the oscillator on), 1 minutes, 2 hours
// (bit 6 clear: 24 hours), 3 weekday (bit 3 VBATEN, the battery used; bit 5 OSCRUN), 4 date, 5 month,
// 6 year (00-99), all BCD. A clock whose oscillator is off (never set, or its power lost without a battery)
// counts as none: rtcget gives FALSE.
MANIFEST { i2c_scl = 1 << 28; i2c_sda = 1 << 29; rtc_wr = #xDE; rtc_rd = #xDF }

LET i2cwait() BE                                       // about 5 microseconds (100 kHz)
{ LET t, n = inw(io_cycles), inw(io_clock) / 200
  UNTIL inw(io_cycles) - t >= n LOOP
}
AND i2cline(m, low) BE
{ LET d = inw(io_gpiodir)
  outw(io_gpiodir, low -> d | m, d & ~m)
}
AND i2csda() = (inw(io_gpioin) & i2c_sda) ~= 0
AND i2cscl() = VALOF                                   // SCL released and high: FALSE if it stays low
{ i2cline(i2c_scl, FALSE)
  FOR i = 1 TO 50 DO { IF (inw(io_gpioin) & i2c_scl) ~= 0 RESULTIS TRUE; i2cwait() }
  RESULTIS FALSE
}
AND i2cstart() = VALOF                                 // (a repeated start too)
{ i2cline(i2c_sda, FALSE)
  UNLESS i2cscl() RESULTIS FALSE
  i2cwait()
  i2cline(i2c_sda, TRUE); i2cwait()
  i2cline(i2c_scl, TRUE); i2cwait()
  RESULTIS TRUE
}
AND i2cstop() BE
{ i2cline(i2c_sda, TRUE); i2cwait()
  i2cscl(); i2cwait()
  i2cline(i2c_sda, FALSE); i2cwait()
}
AND i2cput(b) = VALOF                                  // TRUE if acknowledged
{ LET ack = FALSE
  FOR i = 7 TO 0 BY -1 DO
  { i2cline(i2c_sda, (b >> i & 1) = 0); i2cwait()
    UNLESS i2cscl() RESULTIS FALSE
    i2cwait()
    i2cline(i2c_scl, TRUE)
  }
  i2cline(i2c_sda, FALSE); i2cwait()
  UNLESS i2cscl() RESULTIS FALSE
  i2cwait()
  ack := ~i2csda()
  i2cline(i2c_scl, TRUE); i2cwait()
  RESULTIS ack
}
AND i2cget(more) = VALOF                               // a byte, acknowledged if more are wanted
{ LET b = 0
  i2cline(i2c_sda, FALSE)
  FOR i = 1 TO 8 DO
  { i2cscl(); i2cwait()
    b := b << 1 | (i2csda() -> 1, 0)
    i2cline(i2c_scl, TRUE); i2cwait()
  }
  i2cline(i2c_sda, more); i2cwait()
  i2cscl(); i2cwait()
  i2cline(i2c_scl, TRUE); i2cwait()
  i2cline(i2c_sda, FALSE)
  RESULTIS b
}
AND rtcread(r, v, n) = VALOF                           // n registers from r into v!0...: FALSE if no clock
{ outw(io_gpioout, inw(io_gpioout) & ~(i2c_scl | i2c_sda))   // (the lines' output bits 0: only the directions drive)
  UNLESS i2cstart() & i2cput(rtc_wr) & i2cput(r) & i2cstart() & i2cput(rtc_rd) DO { i2cstop(); RESULTIS FALSE }
  FOR i = 0 TO n - 1 DO v!i := i2cget(i < n - 1)
  i2cstop()
  RESULTIS TRUE
}
AND rtcwrite(r, v, n) = VALOF                          // (in turn: BCPL doesn't fix the order of an expression's &)
{ LET ok = FALSE
  outw(io_gpioout, inw(io_gpioout) & ~(i2c_scl | i2c_sda))
  IF i2cstart() & i2cput(rtc_wr) & i2cput(r) DO        // (a condition's & goes left to right, and stops)
  { ok := TRUE
    FOR i = 0 TO n - 1 UNLESS i2cput(v!i) DO { ok := FALSE; BREAK }
  }
  i2cstop()
  RESULTIS ok
}
AND frombcd(x) = (x >> 4) * 10 + (x & 15)
AND tobcd(x) = x / 10 << 4 | x REM 10

// rtcget(v): TRUE and v!0 ... v!5 the year, month, day, hour, minute and second, v!6 the weekday (0 Sunday ...
// 6 Saturday, as rtcset sets it), or FALSE (no clock, or not set)
AND rtcget(v) = VALOF
{ LET r = VEC 6
  UNLESS rtcread(0, r, 7) RESULTIS FALSE
  IF (r!0 & #x80) = 0 RESULTIS FALSE                   // its oscillator off: never set, or its power lost
  v!0, v!1, v!2 := 2000 + frombcd(r!6), frombcd(r!5 & #x1F), frombcd(r!4 & #x3F)
  v!3 := (r!2 & #x40) = 0 -> frombcd(r!2 & #x3F),      // (24 hours, as rtcset sets it; or 12, with bit 5 PM)
         frombcd(r!2 & #x1F) REM 12 + ((r!2 & #x20) ~= 0 -> 12, 0)
  v!4, v!5, v!6 := frombcd(r!1 & #x7F), frombcd(r!0 & #x7F), (r!3 & 7) - 1
  UNLESS 1 <= v!1 <= 12 & 1 <= v!2 <= 31 & v!3 <= 23 & v!4 <= 59 & v!5 <= 59 RESULTIS FALSE
  RESULTIS TRUE
}

// rtcset(v): the clock set to v!0 ... v!5 (a year 2000-2099): TRUE, or FALSE if there is none. The oscillator
// is stopped first (until OSCRUN clears) and started with the seconds, as the datasheet has it; VBATEN set
AND rtcset(v) = VALOF
{ LET r = VEC 6
  LET y, m, d = v!0, v!1, v!2
  UNLESS 2000 <= y <= 2099 & 1 <= m <= 12 & 1 <= d <= 31 & 0 <= v!3 <= 23 & 0 <= v!4 <= 59 & 0 <= v!5 <= 59 RESULTIS FALSE
  r!0 := 0
  UNLESS rtcwrite(0, r, 1) RESULTIS FALSE
  FOR i = 1 TO 100 DO { UNLESS rtcread(3, r, 1) RESULTIS FALSE; IF (r!0 & #x20) = 0 BREAK }
  IF m < 3 DO m, y := m + 12, y - 1                    // the weekday (1 Sunday ... 7 Saturday): from the day number
  r!3 := (d + (153 * (m - 3) + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 + 2) REM 7 + 1 | #x08
  r!0, r!1, r!2 := 0, tobcd(v!4), tobcd(v!3)
  r!4, r!5, r!6 := tobcd(d), tobcd(v!1), tobcd(v!0 - 2000)
  UNLESS rtcwrite(1, r + 1, 6) RESULTIS FALSE
  r!0 := tobcd(v!5) | #x80                             // ST: running
  RESULTIS rtcwrite(0, r, 1)
}

AND initdevices() BE
{ adddevopen("SD:", sd_open)
  adddevice("NIL:",    nil_rd,  nil_wr)
  adddevice("BOTH:",   con_rd,  both_wr)
  adddevice("SCREEN:", 0,       screen_wr)
  adddevice("UART:",   con_rd,  uart_wr)
  adddevice("CON:",    con_rd,  con_wr)
  selectinput(findinput("CON:"))
  selectoutput(findoutput("CON:"))
}
