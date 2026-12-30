// The native build only: BASIC's code is over 32K bytes, beyond Cintcode's reach (+-32K) for calls between
// a section's functions, so all of them are globals here (basicglobals.h, made by check.sh from basic.b's
// definitions; the OPC7 builds don't see it)
GET "basicglobals"
// basicplat.h for cintsys: input from basic.in, so BASIC can be tested natively
MANIFEST { plat_reserve = 0 }
LET plat_init() BE { LET s = findinput("basic.in"); IF s DO selectinput(s) }
AND plat_memsize() = 400000
AND plat_align(a, b) = 0                      // (no cache here)
AND plat_time() = sys(Sys_cputime) / 10
AND plat_rtcget(v) = FALSE                     // (no calendar clock here)
AND plat_rtcset(v) = FALSE
AND plat_hwreals() = FALSE                    // basic.b's own real arithmetic, not opc7sys.h's:
AND realadd(a, b, r, neg) = 0
AND realmul(a, b, r) = 0
AND realdiv(a, b, r) = 0
AND realint(n, r) = 0
AND realsqr(a, r) = 0
AND realnorm(hi, lo, r) = 0
AND plat_escape() = FALSE
AND plat_call(a, v) = VALOF { writef("(CALL %n)*n", a); RESULTIS 0 }   // no machine code to run here
AND plat_readkey() = -1
AND plat_flushkeys() BE RETURN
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
AND plat_setink(i, c1, c2) BE writef("{ink %n %x3 %x3}*n", i, c1, c2)
AND plat_border(c) BE writef("{border %x3}*n", c)
AND plat_textpen(c) BE writef("{text pen %n}*n", c)
AND plat_textpaper(c) BE writef("{text paper %n}*n", c)
AND plat_dstart(e, f) BE writef("{start %n+%n}*n", e, f)
AND plat_flyback() BE writef("{flyback}*n")
AND plat_cursor(on) BE RETURN                 // (no screen here)
AND plat_charset(c, w0, w1) BE RETURN
AND plat_getchar(c, v) BE v!0, v!1 := 0, 0       // (no shapes: VDU 5's text draws nothing)
AND plat_keydown(k) = FALSE                   // (no keyboard to scan here)
AND plat_rdbyte() = binrdch()                 // (cintsys's rdch drops CRs)
AND plat_open(name, write) = VALOF            // (cintsys's findupdate would make a file that isn't there)
{ IF write = 2 DO
  { LET s = findinput(name)
    UNLESS s RESULTIS 0
    endstream(s)
    RESULTIS findupdate(name)
  }
  RESULTIS write -> findoutput(name), findinput(name)
}
AND plat_seek(scb, n) = VALOF { LET v = VEC 1; v!0, v!1 := n >> 12, n & 4095; RESULTIS point(scb, v) }
AND plat_ext(scb) = -1                        // not known: BASIC reads the file to find it
AND plat_delete(name) = deletefile(name)
AND plat_rename(a, b) = renamefile(a, b)
AND plat_mkdir(name) = FALSE                  // (no directories here)
AND plat_why() = why_notfound
AND plat_cat(name) = FALSE
AND plat_arg() = 0
