// kbtest.b - test of the PS/2 keyboard (30/11/2026): the keys kbtest.ps2 types (as scan codes, through
// sys_tb.v's keyboard model and opc7_ps2.v), read by rdch (CON RDCH, the keyboard or the UART) until a
// full stop, each printed as hex (the UK layout's own keys among them: " pound \ @ #); then KM TEST ESCAPE twice (Esc was pressed: 1, then 0) and KM GET
// SHIFT (all released, Caps Lock off: 0). On the board, type the same keys yourself. The output goes to
// the UART and the screen (BOTH:), so it can be watched on the display while typing.
GET "libhdr"
GET "opc7sys"

LET start() = VALOF
{ LET ch = 0
  initstreams()
  selectoutput(findoutput("BOTH:"))
  writes("kbtest*n")
  { ch := rdch()
    writef("%x2 ", ch)
  } REPEATUNTIL ch = '.'
  newline()
  writef("escape %n", sys(Sys_ext, KM_TEST_ESCAPE, 0))
  writef(" %n*n", sys(Sys_ext, KM_TEST_ESCAPE, 0))
  writef("shift %n*n", sys(Sys_ext, KM_GET_SHIFT, 0))
  RESULTIS 0
}
