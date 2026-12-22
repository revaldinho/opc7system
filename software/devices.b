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
