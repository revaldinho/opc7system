// devices.b - the OPC7 system's devices for streams.b, and its I/O and display from BCPL (24/11/2026).
// Everything goes through the boot ROM's jump block (28/11/2026: ../doc/jumpblock.md): a call with one
// argument or none by sys(Sys_ext, slot, a), with more through JB_BCPL, which puts them in r1-r5.
SECTION "DEVICES"
GET "libhdr"
GET "opc7sys"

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

AND initdevices() BE
{ adddevice("NIL:",    nil_rd,  nil_wr)
  adddevice("BOTH:",   uart_rd, both_wr)
  adddevice("SCREEN:", 0,       screen_wr)
  adddevice("UART:",   uart_rd, uart_wr)
  selectinput(findinput("UART:"))
  selectoutput(findoutput("UART:"))
}
