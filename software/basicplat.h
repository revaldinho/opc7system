// basicplat.h - OPC7 BASIC's platform part on the OPC7 system (basic.b GETs it after opc7sys.h). A
// cintsys version of it lets the interpreter be built and tested natively.
MANIFEST { plat_reserve = 8192 }              // words of heap left free beside BASIC's memory

LET plat_init() BE initstreams()
AND plat_memsize() = maxvec() - plat_reserve  // the words BASIC can have, after its other vectors
AND plat_time() = sys(Sys_cputime) / 10       // centiseconds
AND plat_escape() = sys(Sys_ext, KM_TEST_ESCAPE, 0) = 1
AND plat_readkey() = sys(Sys_ext, CON_READ_CHAR, 0)  // a key, or -1 if none is waiting
AND plat_cls() BE scrclear()
AND plat_tab(x, y) BE scrgoto(x, y)
