// devices.b - the OPC7 system's devices for streams.b, and its I/O and display from BCPL (24/11/2026).
// Everything goes through the boot ROM's entries (../system/opc7sys_screen.s) by sys(Sys_ext, ...).
SECTION "DEVICES"
GET "libhdr"
GET "opc7sys"

LET inw(port)                  = sys(Sys_ext, rom_inw, port)
AND outw(port, value)          BE sys(Sys_ext, rom_outw, port, value)
AND outblk(port, v, n)         BE sys(Sys_ext, rom_outblk, port, v, n)
AND inblk(port, v, n)          BE sys(Sys_ext, rom_inblk, port, v, n)
AND fillports(port, value, n)  BE sys(Sys_ext, rom_fill, port, value, n)

AND scrclear()                 BE sys(Sys_ext, rom_clear, 0)
AND scrdraw(ch, col, row)      BE sys(Sys_ext, rom_draw, ch, col, row)
AND scrscroll()                BE sys(Sys_ext, rom_scroll, 0)
AND scrgoto(col, row)          BE outw(io_cursor, (row << 8) + col)
AND scrcolours(fg, bg, border) BE
  outw(io_vidctl, (border << 12) + (bg << 8) + (fg << 4) + (inw(io_vidctl) & 2) + 1)
AND scrcursor(on)              BE
{ LET c = inw(io_vidctl) & #x7FFD
  outw(io_vidctl, on -> c + 2, c)
}

AND plot(x, y, on) BE IF 0 <= x < scr_w & 0 <= y < scr_h DO
{ LET port = io_frame + (y << 4) + (x >> 5)
  LET bit  = #x80000000 >> (x & 31)
  LET w    = inw(port)
  outw(port, on -> w | bit, w & ~bit)
}

AND drawline(x0, y0, x1, y1, on) BE
{ LET dx = ABS(x1 - x0)
  LET dy = ABS(y1 - y0)
  LET sx = x0 < x1 -> 1, -1
  LET sy = y0 < y1 -> 1, -1
  LET err = dx - dy
  { LET e2 = 2 * err
    plot(x0, y0, on)
    IF x0 = x1 & y0 = y1 RETURN
    IF e2 > -dy DO err, x0 := err - dy, x0 + sx
    IF e2 < dx  DO err, y0 := err + dx, y0 + sy
  } REPEAT
}

// the devices: the UART straight to the ROM (sawrch, sardch)
AND uart_wr(scb, ch)   = sawrch(ch)
AND uart_rd(scb)       = sardch()
AND screen_wr(scb, ch) = sys(Sys_ext, rom_wrch, ch)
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
