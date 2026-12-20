        # opc7sys_muldiv.s - the multiply and divide routines of the OPC7 syslib for the OPC7 system, with its
        # co-processor (opc7_mdc.v, I/O 0x90-0x9F, 20/12/2026). sysrun.sh gives it to sial2opc.py in place
        # of opc/bcpl/opc7_muldiv.s (the software versions, used with MDC=0), with the same entry
        # points, registers and results; see that file for what each does. A result is read straight after
        # the operation starts: the read waits until it is ready (a multiply's 2 cycles, a divide's 6 and
        # one a quotient bit).
        # Interrupt handlers don't use the co-processor (doc/jumpblock.md), so these sequences need not be
        # protected from them.

        # __mul (sial2opc.py's code): r1 := r2 * r1, the low 32 bits (the same signed or unsigned)
        # __mul4 (bcplcgopc7.b's): the same
__mul:
__mul4:
        out     r1, r0, MDC_A
        out     r2, r0, MDC_MULU
        in      r1, r0, MDC_LO
        RTS     ()

        # __div, __div4: r1 := r2 / r1;  __xdiv: r1 := r1 / r2  (truncated towards zero; / 0 gives 0)
__div:
__div4:
        out     r2, r0, MDC_A
        out     r1, r0, MDC_DIVS
        in      r1, r0, MDC_LO
        RTS     ()
__xdiv:
        out     r1, r0, MDC_A
        out     r2, r0, MDC_DIVS
        in      r1, r0, MDC_LO
        RTS     ()

        # __mod, __mod4: r1 := r2 MOD r1;  __xmod: r1 := r1 MOD r2  (the dividend's sign; MOD 0 gives the dividend)
__mod:
__mod4:
        out     r2, r0, MDC_A
        out     r1, r0, MDC_DIVS
        in      r1, r0, MDC_HI
        RTS     ()
__xmod:
        out     r1, r0, MDC_A
        out     r2, r0, MDC_DIVS
        in      r1, r0, MDC_HI
        RTS     ()

        # sys(Sys_muldiv, A, B, C, D): r1 := (A * B) / C, result2 := (A * B) MOD C, the product signed, to 64
        # bits; with C = 0 divided by 2^16 (D = 0), 2^20 (D = 1) or 2^24 (D otherwise). The signed divide
        # gives the signs opc7_muldiv.s's table does (the quotient truncated, the remainder the product's).
        # __Sys_muldiv: from __sys, A-D at P!4-P!7 (r11); r2 and r3 kept.
__Sys_muldiv:
        ld      r1, r11, 4
        out     r1, r0, MDC_A
        ld      r1, r11, 5
        out     r1, r0, MDC_MULS       # {HI, LO} := A * B
        ld      r1, r11, 6             # C
        ld      r4, r11, 7             # D
        lmov    pc, smd_c
        # __sysr_muldiv: from bcplcgopc7.b's code through __sys_regargs: A and B in r2 and r3, C and D at
        # P!6 and P!7; returns as a compiled function does (r11 back to the caller's P). r5-r8 kept.
__sysr_muldiv:
        out     r2, r0, MDC_A
        out     r3, r0, MDC_MULS
        ld      r1, r11, 6
        ld      r4, r11, 7
        ld      r11, r11
smd_c:                                 # r1 C, r4 D: divide the product
        cmp     r1, r0
        nz.lmov pc, smd_div
        movt    r1, r0, 0x0100         # C = 0: 2^24,
        cmp     r4, r0, 2
        mi.movt r1, r0, 0x0010         # 2^20 if D < 2,
        cmp     r4, r0
        z.movt  r1, r0, 0x0001         # 2^16 if D = 0
smd_div:
        out     r1, r0, MDC_DIVS64
        in      r1, r0, MDC_LO
        in      r4, r0, MDC_HI
        sto     r4, r12, result2
        RTS     ()
