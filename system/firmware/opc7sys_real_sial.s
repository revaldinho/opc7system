        # opc7sys_real_sial.s - opc7sys_real.s's entries for code from sial2opc.py (sysrun.sh without CG):
        # argument 1 in r1, the others at P!4 onwards in the new frame, r3, which these don't enter.
        # The globals are opc7sys.h's.
        ## GLOBAL 286 realadd_sial
        ## GLOBAL 287 realmul_sial
        ## GLOBAL 288 realdiv_sial
        ## GLOBAL 289 realint_sial
        ## GLOBAL 290 realsqr_sial
        ## GLOBAL 291 realnorm_sial
realadd_sial:
        ld      r2, r3, 4
        ld      r4, r3, 6
        ld      r3, r3, 5
        lmov    pc, real_add
realmul_sial:
        ld      r2, r3, 4
        ld      r3, r3, 5
        lmov    pc, real_mul
realdiv_sial:
        ld      r2, r3, 4
        ld      r3, r3, 5
        lmov    pc, real_div
realint_sial:
        ld      r2, r3, 4
        lmov    pc, real_int
realsqr_sial:
        ld      r2, r3, 4
        lmov    pc, real_sqr
realnorm_sial:
        ld      r2, r3, 4
        ld      r3, r3, 5
        lmov    pc, real_norm
