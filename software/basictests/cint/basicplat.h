// basicplat.h for cintsys: input from basic.in, so BASIC can be tested natively
MANIFEST { plat_reserve = 0 }
LET plat_init() BE { LET s = findinput("basic.in"); IF s DO selectinput(s) }
AND plat_memsize() = 400000
AND plat_time() = sys(Sys_cputime) / 10
AND plat_escape() = FALSE
AND plat_readkey() = -1
AND plat_cls() BE RETURN
AND plat_tab(x, y) BE RETURN
AND plat_open(name, write) = write -> findoutput(name), findinput(name)
AND plat_ext(scb) = -1                        // not known: BASIC reads the file to find it
AND plat_delete(name) = deletefile(name)
AND plat_cat(name) = FALSE
AND plat_arg() = 0
