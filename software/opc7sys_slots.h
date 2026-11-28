// opc7sys_slots.h - made by ../system/mkjump.py from its table: do not edit (see ../doc/jumpblock.md)
// The jump block's slots, for sys(Sys_ext, slot, a) or callrom(slot, a, b, c, d, e) (opc7sys.h)
MANIFEST {
  KL_VERSION = #x0800
  KL_TIME_PLEASE = #x0801
  KL_TIME_SET = #x0802
  KL_DELAY = #x0803
  KL_CYCLES = #x0804
  KL_CLOCK = #x0805
  KL_FLUSH_CACHES = #x0806
  KL_SET_VECTOR = #x0807
  KL_SET_INTERRUPT = #x0808
  TXT_OUTPUT = #x0820
  TXT_CLEAR = #x0821
  TXT_DRAW_CHAR = #x0822
  TXT_SCROLL = #x0823
  TXT_SET_CURSOR = #x0824
  TXT_GET_CURSOR = #x0825
  TXT_CUR_ON = #x0826
  TXT_CUR_OFF = #x0827
  TXT_SET_COLOURS = #x0828
  TXT_GET_COLOURS = #x0829
  GRA_PLOT = #x0840
  GRA_TEST = #x0841
  GRA_LINE = #x0842
  SCR_PRESENT = #x0860
  SCR_ON = #x0861
  SCR_OFF = #x0862
  SCR_WAIT_FLYBACK = #x0863
  SIO_READ_CHAR = #x08A0
  SIO_WAIT_CHAR = #x08A1
  SIO_WRITE_CHAR = #x08A2
  SIO_TEST = #x08A3
  SIO_FLUSH = #x08A4
  CON_WRCH = #x08C0
  CON_RDCH = #x08C1
  CON_READ_CHAR = #x08C2
  CON_SET_OUTPUT = #x08C3
  IO_IN = #x08E0
  IO_OUT = #x08E1
  IO_IN_BLOCK = #x08E2
  IO_OUT_BLOCK = #x08E3
  IO_FILL = #x08E4
  JB_BCPL = #x09E0
}
