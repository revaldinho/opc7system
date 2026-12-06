// The native build only: BASIC's code is over 32K bytes, beyond Cintcode's reach (+-32K) for calls between
// a section's functions, so the early ones, called from all over, are globals here (not in the OPC7 builds)
GLOBAL {
  kw: ug + 0
  kwinit: ug + 1
  isletter: ug + 2
  isdigit: ug + 3
  isalnum: ug + 4
  ctinit: ug + 5
  hexval: ug + 6
  out: ug + 7
  outs: ug + 8
  mcall: ug + 9
  newl: ug + 10
  numstr: ug + 11
  width: ug + 12
  error: ug + 13
  escchk: ug + 14
  newtmp: ug + 15
  tmpstr: ug + 16
  lineno: ug + 17
  linelen: ug + 18
  atend: ug + 19
  findline: ug + 20
  moveup: ug + 21
  movedown: ug + 22
  insertline: ug + 23
  donew: ug + 24
  doold: ug + 25
  putlineno: ug + 26
  getlineno: ug + 27
  matchkw: ug + 28
  tokenise: ug + 29
  outnum5: ug + 30
  listline: ug + 31
  skipsp: ug + 32
  nextc: ug + 33
  endofstmt: ug + 34
  expect: ug + 35
  toeol: ug + 36
  readnum: ug + 37
  clearvars: ug + 38
  varalloc: ug + 39
  isnamestart: ug + 40
}
// basicplat.h for cintsys: input from basic.in, so BASIC can be tested natively
MANIFEST { plat_reserve = 0 }
LET plat_init() BE { LET s = findinput("basic.in"); IF s DO selectinput(s) }
AND plat_memsize() = 400000
AND plat_time() = sys(Sys_cputime) / 10
AND plat_escape() = FALSE
AND plat_call(a, x, y, z) = VALOF { writef("(CALL %n)*n", a); RESULTIS 0 }   // no machine code to run here
AND plat_readkey() = -1
AND plat_cls() BE RETURN
AND plat_tab(x, y) BE RETURN
// graphics: each call written out (the tests check what BASIC asks for); no pixels, so POINT gives 0
AND plat_getmode() = 0
AND plat_modeinfo(n, v) = VALOF { UNLESS n = 0 RESULTIS FALSE; v!0, v!1, v!2 := 512, 256, 1; RESULTIS TRUE }
AND plat_setmode(n) BE writef("{mode %n}*n", n)
AND plat_pen(c, a) BE writef("{pen %n,%n}*n", c, a)
AND plat_plot(x, y, m) BE writef("{plot %n,%n %n}*n", x, y, m)
AND plat_line(x0, y0, x1, y1, m) BE writef("{line %n,%n %n,%n %n}*n", x0, y0, x1, y1, m)
AND plat_rect(x, y, w, h, m) BE writef("{rect %n,%n %nx%n %n}*n", x, y, w, h, m)
AND plat_tri(v, m) BE writef("{tri %n,%n %n,%n %n,%n %n}*n", v!0, v!1, v!2, v!3, v!4, v!5, m)
AND plat_point(x, y) = VALOF { writef("{point %n,%n}*n", x, y); RESULTIS 0 }
AND plat_colours(fg, bg) BE writef("{colours %n,%n}*n", fg, bg)
AND plat_open(name, write) = write -> findoutput(name), findinput(name)
AND plat_ext(scb) = -1                        // not known: BASIC reads the file to find it
AND plat_delete(name) = deletefile(name)
AND plat_cat(name) = FALSE
AND plat_arg() = 0
