// devices.b - the OPC7 system's devices for streams.b, and its I/O and display from BCPL (24/11/2026).
// Everything goes through the boot ROM's jump block (28/11/2026: ../doc/jumpblock.md): a call with one
// argument or none by sys(Sys_ext, slot, a), with more through JB_BCPL, which puts them in r1-r5.
SECTION "DEVICES"
GET "libhdr"
GET "opc7sys"

MANIFEST { sd_h = scb_endfn + 1; sd_upb = sd_h }   // an SD: file's stream: its fat.b handle
STATIC { sdfree = 0 }                               // closed SD: streams (freevec gives nothing back)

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

// the devices: the UART straight to the syslib (sawrch, sardch: CON WRCH and CON RDCH)
AND uart_wr(scb, ch)   = sawrch(ch)
AND uart_rd(scb)       = sardch()
AND screen_wr(scb, ch) = sys(Sys_ext, TXT_OUTPUT, ch)
AND both_wr(scb, ch)   = VALOF { screen_wr(scb, ch); RESULTIS sawrch(ch) }
AND nil_wr(scb, ch)    = TRUE
AND nil_rd(scb)        = endstreamch

// SD: files (fat.b), read or written (from the start): a stream of its own for each, closed by endstream
AND sd_rd(scb)  = fatrdch(scb!sd_h)
AND sd_wr(scb, ch) = fatwrch(scb!sd_h, ch)
AND sd_end(scb) BE { fatclose(scb!sd_h); scb!0 := sdfree; sdfree := scb }   // kept for the next open
AND sd_open(path, write) = VALOF
{ LET h, scb = 0, 0
  h := write -> fatcreate(path), fatopen(path)            // writing (04/12/2026): from the file's start
  UNLESS h RESULTIS 0
  IF fatsize(h) = maxint DO { fatclose(h); RESULTIS 0 }    // a directory
  scb := sdfree
  TEST scb THEN sdfree := scb!0 ELSE scb := getvec(sd_upb)
  FOR i = 0 TO sd_upb DO scb!i := 0
  scb!scb_id, scb!scb_type := (write -> id_outscb, id_inscb), 0
  TEST write THEN scb!scb_wrfn := sd_wr ELSE scb!scb_rdfn := sd_rd
  scb!scb_endfn := sd_end
  scb!sd_h := h
  RESULTIS scb
}

AND initdevices() BE
{ adddevopen("SD:", sd_open)
  adddevice("NIL:",    nil_rd,  nil_wr)
  adddevice("BOTH:",   uart_rd, both_wr)
  adddevice("SCREEN:", 0,       screen_wr)
  adddevice("UART:",   uart_rd, uart_wr)
  selectinput(findinput("UART:"))
  selectoutput(findoutput("UART:"))
}
