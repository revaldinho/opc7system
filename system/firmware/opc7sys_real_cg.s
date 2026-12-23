        # opc7sys_real_cg.s - opc7sys_real.s's entries for code from bcplcgopc7.b (sysrun.sh with CG=1):
        # arguments 1-3 in r1-r3, the 4th at P!6, r11 already the new P. The globals are opc7sys.h's.
        ## GLOBAL 286 realadd_cg
        ## GLOBAL 287 realmul_cg
        ## GLOBAL 288 realdiv_cg
        ## GLOBAL 289 realint_cg
        ## GLOBAL 290 realsqr_cg
        ## GLOBAL 291 realnorm_cg
realadd_cg:
        ld      r4, r11, 6
        ld      r11, r11
        lmov    pc, real_add
realmul_cg:
        ld      r11, r11
        lmov    pc, real_mul
realdiv_cg:
        ld      r11, r11
        lmov    pc, real_div
realint_cg:
        ld      r11, r11
        lmov    pc, real_int
realsqr_cg:
        ld      r11, r11
        lmov    pc, real_sqr
realnorm_cg:
        ld      r11, r11
        lmov    pc, real_norm
