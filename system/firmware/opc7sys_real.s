        # opc7sys_real.s - OPC7 BASIC's real arithmetic (software/basic.b) on the multiply/divide unit
        # (hardware/opc7_mdc.v), 21/12/2026. sysrun.sh links it, with the entries for the compiler's
        # calling convention (opc7sys_real_cg.s or opc7sys_real_sial.s), into a program whose source has a
        # "// sysrun-asm: opc7sys_real" line. BASIC uses it if the unit is there, and its own BCPL versions
        # if not; the two give the same results to the last bit.
        #
        # A real is two words: m, the mantissa (its top bit set; 0 for zero), and x = (e + 1024) << 1 | s:
        # (-1)^s * m * 2^(e - 32). Here r1-r3 are the arguments, r3 (realint, realsqr: r2) the address of the result,
        # which must not be an operand's; r1 returns 0, or 1 if the result is too big (nothing stored).
        # Results are rounded half up; below 2^-1001 they are 0. r1-r4 are changed, r5-r8 kept.
        # A shift by a variable distance is a multiply by a power of two (real_pow2).

        # real_mul: r3!0, r3!1 := r1 * r2
real_mul:
        ld      r4, r1, 1              # xa
        ld      r1, r1                 # ma
        z.lmov  pc, real_zero
        out     r1, r0, MDC_A
        ld      r1, r2, 1              # xb
        ld      r2, r2                 # mb
        z.lmov  pc, real_zero
        out     r2, r0, MDC_MULU
        mov     r2, r4                 # the exponents added, the signs XORed: xa + xb, less the carry
        and     r2, r1                 # out of the sign bits (2 if both are set), less one bias
        and     r2, r0, 1
        add     r4, r1
        sub     r4, r2
        sub     r4, r2, 2048
        in      r2, r0, MDC_LO
        in      r1, r0, MDC_HI
        mi.lmov pc, real_round
        add     r2, r2                 # (the product of two mantissas needs at most one shift)
        rol     r1, r1
        sub     r4, r0, 2

        # r1 the mantissa, r2 the bits below it, r4 x, r3 the result's address: round, check and store
real_round:
        add     r2, r2
real_round_c:                          # (the carry: the bit to round by)
        nc.lmov pc, real_pack
        add     r1, r0, 1
        nc.lmov pc, real_pack
        movt    r1, r0, -32768         # rounded up to 2^32
        add     r4, r0, 2
real_pack:
        scmp    r4, r0, 48             # e < -1000
        mi.lmov pc, real_zero
        scmp    r4, r0, 4050           # e > 1000
        pl.lmov pc, real_big
        sto     r1, r3
        sto     r4, r3, 1
        mov     r1, r0
        RTS     ()
real_zero:
        sto     r0, r3
        sto     r0, r3, 1
        mov     r1, r0
        RTS     ()
real_big:
        mov     r1, r0, 1
        RTS     ()

        # real_div: r3!0, r3!1 := r1 / r2 (r2 not zero: the caller's check)
real_div:
        ld      r4, r2, 1              # xb
        ld      r2, r2
        sto     r2, r3                 # mb, kept in the result
        ld      r2, r1, 1              # xa
        ld      r1, r1                 # ma
        z.lmov  pc, real_zero
        sub     r2, r4                 # the exponents subtracted, the signs XORed: xa - xb, and 2 more
        and     r4, r2                 # if the sign bits borrowed (sa 0, sb 1)
        and     r4, r0, 1
        add     r2, r4
        add     r2, r4, 2048
        ld      r4, r3                 # mb
        cmp     r1, r4
        c.lmov  pc, rdv_ge
        sto     r2, r3, 1              # ma < mb: ma * 2^32 / mb
        out     r0, r0, MDC_LO
        lmov    pc, rdv_go
rdv_ge:
        add     r2, r0, 2              # ma >= mb: ma * 2^31 / mb, the exponent one more
        sto     r2, r3, 1
        mov     r2, r0
        lsr     r1, r1
        ror     r2, r2
        out     r2, r0, MDC_LO
rdv_go:
        out     r1, r0, MDC_HI
        out     r4, r0, MDC_DIVU64
        in      r1, r0, MDC_LO         # (its top bit is set, either way)
        in      r2, r0, MDC_HI
        add     r2, r2                 # the next bit: 1 if twice the remainder is mb or more
        nc.cmp  r2, r4
        ld      r4, r3, 1
        lmov    pc, real_round_c

        # real_int: r2!0, r2!1 := the integer r1
real_int:
        mov     r3, r2
        mov     r4, r0, 2112           # (32 + 1024) << 1
        cmp     r1, r0
        z.lmov  pc, real_zero
        pl.lmov pc, rin_pos
        not     r1, r1, -1             # (-minint is minint: 2^31 unsigned)
        add     r4, r0, 1
rin_pos:
        out     r1, r0, MDC_A
        in      r2, r0, MDC_CLZ
        sub     r4, r2
        sub     r4, r2
        lmov    r1, real_pow2
        add     r2, r1
        ld      r2, r2
        out     r2, r0, MDC_MULU
        in      r1, r0, MDC_LO
        sto     r1, r3
        sto     r4, r3, 1
        mov     r1, r0
        RTS     ()

        # real_norm: r3!0, r3!1 := the 64-bit unsigned integer r1 (high), r2 (low), rounded (BASIC's rnorm(hi, lo,
        # 64, 0); 23/12/2026). The two words are shifted up by the high word's leading zeros, a multiply each
real_norm:
        mov     r4, r0, 2176           # (64 + 1024) << 1
        cmp     r1, r0
        nz.lmov pc, rno_hi
        cmp     r2, r0
        z.lmov  pc, real_zero
        mov     r1, r2                 # the high word 0: the low word in its place
        mov     r2, r0
        sub     r4, r0, 64
rno_hi: PUSH    (r5)
        out     r1, r0, MDC_A
        in      r5, r0, MDC_CLZ
        cmp     r5, r0
        z.lmov  pc, rno_r
        sub     r4, r5
        sub     r4, r5
        lmov    r1, real_pow2
        add     r5, r1
        ld      r5, r5                 # 2^n
        out     r5, r0, MDC_MULU       # (A still the high word)
        in      r1, r0, MDC_LO
        out     r2, r0, MDC_A
        out     r5, r0, MDC_MULU
        in      r2, r0, MDC_LO
        in      r5, r0, MDC_HI         # the low word's top bits, into the high word
        or      r1, r5
rno_r:  POP     (r5)
        lmov    pc, real_round

        # real_add: r3!0, r3!1 := r1 + r2, or r1 - r2 if r4 is 1
real_add:
        PUSH    (r5)
        PUSH    (r6)
        PUSH    (r7)
        ld      r5, r2, 1              # xb
        xor     r5, r4
        mov     r4, r5
        ld      r6, r2                 # mb
        ld      r2, r1, 1              # xa
        ld      r1, r1                 # ma
        z.lmov  pc, rad_b
        cmp     r6, r0
        z.lmov  pc, rad_a
        mov     r7, r2                 # r7: 1 if the signs differ
        xor     r7, r5
        and     r7, r0, 1
        xor     r4, r7                 # r4: twice the exponents' difference
        not     r4, r4, -1
        add     r4, r2
        mi.lmov pc, rad_swap
        nz.lmov pc, rad_align
        cmp     r1, r6
        c.lmov  pc, rad_same
rad_swap:                              # a the larger: r1, r2 its m and x; r6 the other's m
        xor     r1, r6
        xor     r6, r1
        xor     r1, r6
        mov     r2, r5
        not     r4, r4, -1
        z.lmov  pc, rad_same
rad_align:                             # the smaller, 64 bits, shifted right: r6, r5
        lsr     r4, r4
        cmp     r4, r0, 32
        c.lmov  pc, rad_far
        lmov    r5, real_pow2+32       # by 1-31
        sub     r5, r4
        ld      r5, r5
        out     r6, r0, MDC_A
        out     r5, r0, MDC_MULU
        in      r5, r0, MDC_LO
        in      r6, r0, MDC_HI
        lmov    pc, rad_op
rad_far:
        mov     r5, r6                 # by 32
        mov     r6, r0
        cmp     r4, r0, 32
        z.lmov  pc, rad_op
        out     r5, r0, MDC_A
        mov     r5, r0
        cmp     r4, r0, 64
        c.lmov  pc, rad_op             # by 64 or more: nothing left
        lmov    r5, real_pow2+64       # by 33-63
        sub     r5, r4
        ld      r5, r5
        out     r5, r0, MDC_MULU
        in      r5, r0, MDC_HI
        lmov    pc, rad_op
rad_same:
        mov     r5, r0
rad_op:
        cmp     r7, r0
        nz.lmov pc, rad_sub
        add     r1, r6
        nc.lmov pc, rad_done
        ror     r1, r1                 # a carry: down a place
        ror     r5, r5
        add     r2, r0, 2
        lmov    pc, rad_done
rad_sub:
        sub     r1, r6
        not     r5, r5, -1
        z.lmov  pc, rad_nb
        sub     r1, r0, 1
rad_nb:
        cmp     r1, r0
        mi.lmov pc, rad_done
        nz.lmov pc, rad_norm
        mov     r1, r5                 # nothing in the high word
        z.lmov  pc, rad_pop            # (0: r1 and r2 as real_pack's zero)
        mov     r5, r0
        sub     r2, r0, 64
rad_norm:                              # up until the top bit is set
        out     r1, r0, MDC_A
        in      r4, r0, MDC_CLZ
        sub     r2, r4
        sub     r2, r4
        lmov    r6, real_pow2
        add     r4, r6
        ld      r4, r4
        out     r4, r0, MDC_MULU
        in      r1, r0, MDC_LO
        out     r5, r0, MDC_A
        out     r4, r0, MDC_MULU
        in      r6, r0, MDC_HI
        in      r5, r0, MDC_LO
        or      r1, r6
rad_done:
        mov     r4, r2
        mov     r2, r5
        POP     (r7)
        POP     (r6)
        POP     (r5)
        lmov    pc, real_round
rad_b:                                 # a is 0: b
        mov     r1, r6
        mov     r2, r5
rad_a:                                 # b is 0: a
        mov     r4, r2
        POP     (r7)
        POP     (r6)
        POP     (r5)
        cmp     r1, r0
        z.lmov  pc, real_zero
        lmov    pc, real_pack
rad_pop:
        POP     (r7)
        POP     (r6)
        POP     (r5)
        lmov    pc, real_zero

        # real_sqr: r2!0, r2!1 := the square root of r1 (positive, not zero: the caller's check). The root of
        # N = r1:r4, the mantissa made 64 bits with an even exponent: an estimate good to 8 bits from a table,
        # two steps of Newton's method (r := (r + N / r) / 2: 17 bits, then 32; never below the root's whole
        # part), then N - r * r corrects and rounds it exactly.
real_sqr:
        PUSH    (r5)
        PUSH    (r6)
        ld      r3, r1, 1
        ld      r1, r1
        mov     r4, r0
        lsr     r3, r3                 # e + 1024
        mov     r5, r3
        lsr     r5, r5
        nc.lmov pc, rsq_even
        lsr     r1, r1                 # odd: N down a place
        ror     r4, r4
        add     r3, r0, 1
rsq_even:
        add     r3, r0, 1024           # half of it, + 512, << 1: the result's x
        sto     r3, r2, 1
        bperm   r3, r1, 0x4443         # N's top 8 bits, 64-255
        lmov    r5, real_roots-64
        add     r3, r5
        ld      r3, r3
        cmp     r1, r3                 # (only within 1 of 2^32: r3 is the root already)
        c.lmov  pc, rsq_check
        out     r4, r0, MDC_LO
        out     r1, r0, MDC_HI
        out     r3, r0, MDC_DIVU64
        in      r5, r0, MDC_LO
        add     r3, r5
        ror     r3, r3
        cmp     r1, r3                 # (only within 1 of 2^32: r3 is the root already)
        c.lmov  pc, rsq_check
        out     r4, r0, MDC_LO
        out     r1, r0, MDC_HI
        out     r3, r0, MDC_DIVU64
        in      r5, r0, MDC_LO
        add     r3, r5
        ror     r3, r3
rsq_check:
        out     r3, r0, MDC_A
        out     r3, r0, MDC_MULU
        mov     r5, r4
        in      r6, r0, MDC_LO
        sub     r5, r6                 # N - r * r: the low word
        in      r6, r0, MDC_HI
        nc.add  r6, r0, 1
        cmp     r1, r6
        c.lmov  pc, rsq_ok
        sub     r3, r0, 1              # below 0: r one too big
        lmov    pc, rsq_check
rsq_ok:
        nz.lmov pc, rsq_up             # more than r: the root is nearer r + 1
        cmp     r3, r5
        c.lmov  pc, rsq_store
rsq_up:
        add     r3, r0, 1
        nc.lmov pc, rsq_store
        movt    r3, r0, -32768         # rounded up to 2^32
        ld      r4, r2, 1
        add     r4, r0, 2
        sto     r4, r2, 1
rsq_store:
        sto     r3, r2
        POP     (r6)
        POP     (r5)
        mov     r1, r0
        RTS     ()

real_pow2:                             # 2^0 to 2^31
        WORD    0x00000001, 0x00000002, 0x00000004, 0x00000008
        WORD    0x00000010, 0x00000020, 0x00000040, 0x00000080
        WORD    0x00000100, 0x00000200, 0x00000400, 0x00000800
        WORD    0x00001000, 0x00002000, 0x00004000, 0x00008000
        WORD    0x00010000, 0x00020000, 0x00040000, 0x00080000
        WORD    0x00100000, 0x00200000, 0x00400000, 0x00800000
        WORD    0x01000000, 0x02000000, 0x04000000, 0x08000000
        WORD    0x10000000, 0x20000000, 0x40000000, 0x80000000
real_roots:                            # the square root of (i + 0.5) * 2^56, i 64 to 255 (255: 2^32 - 1)
        WORD    0x807FC03F, 0x817DC6A7, 0x8279DE81, 0x837412ED
        WORD    0x846C6E9D, 0x8562FBE3, 0x8657C4B0, 0x874AD29C
        WORD    0x883C2EEB, 0x892BE28C, 0x8A19F623, 0x8B067209
        WORD    0x8BF15E52, 0x8CDAC2CC, 0x8DC2A707, 0x8EA91255
        WORD    0x8F8E0BCC, 0x90719A4C, 0x9153C47E, 0x923490D6
        WORD    0x9314059A, 0x93F228DD, 0x94CF0088, 0x95AA9257
        WORD    0x9684E3DA, 0x975DFA7D, 0x9835DB82, 0x990C8C08
        WORD    0x99E21109, 0x9AB66F5E, 0x9B89ABBC, 0x9C5BCABC
        WORD    0x9D2CD0D6, 0x9DFCC265, 0x9ECBA3A7, 0x9F9978BF
        WORD    0xA06645B6, 0xA1320E7A, 0xA1FCD6E1, 0xA2C6A2AA
        WORD    0xA38F757B, 0xA45752E5, 0xA51E3E64, 0xA5E43B5D
        WORD    0xA6A94D22, 0xA76D76F3, 0xA830BBFA, 0xA8F31F51
        WORD    0xA9B4A400, 0xAA754CFD, 0xAB351D2D, 0xABF41766
        WORD    0xACB23E6E, 0xAD6F94FC, 0xAE2C1DB7, 0xAEE7DB39
        WORD    0xAFA2D00E, 0xB05CFEB4, 0xB116699B, 0xB1CF1329
        WORD    0xB286FDB6, 0xB33E2B8C, 0xB3F49EED, 0xB4AA5A0E
        WORD    0xB55F5F18, 0xB613B02A, 0xB6C74F59, 0xB77A3EB0
        WORD    0xB82C802F, 0xB8DE15CC, 0xB98F0176, 0xBA3F4511
        WORD    0xBAEEE277, 0xBB9DDB7D, 0xBC4C31EB, 0xBCF9E785
        WORD    0xBDA6FE03, 0xBE537719, 0xBEFF5470, 0xBFAA97AB
        WORD    0xC0554267, 0xC0FF5637, 0xC1A8D4A9, 0xC251BF45
        WORD    0xC2FA178A, 0xC3A1DEF2, 0xC44916F1, 0xC4EFC0F4
        WORD    0xC595DE62, 0xC63B709D, 0xC6E07900, 0xC784F8E1
        WORD    0xC828F191, 0xC8CC645C, 0xC96F5286, 0xCA11BD51
        WORD    0xCAB3A5F9, 0xCB550DB5, 0xCBF5F5B6, 0xCC965F2A
        WORD    0xCD364B3A, 0xCDD5BB0A, 0xCE74AFBA, 0xCF132A65
        WORD    0xCFB12C23, 0xD04EB607, 0xD0EBC920, 0xD1886679
        WORD    0xD2248F1A, 0xD2C04406, 0xD35B863C, 0xD3F656B9
        WORD    0xD490B675, 0xD52AA665, 0xD5C4277B, 0xD65D3AA5
        WORD    0xD6F5E0CD, 0xD78E1ADC, 0xD825E9B5, 0xD8BD4E3A
        WORD    0xD954494A, 0xD9EADBBE, 0xDA810671, 0xDB16CA36
        WORD    0xDBAC27E0, 0xDC412040, 0xDCD5B422, 0xDD69E450
        WORD    0xDDFDB192, 0xDE911CAE, 0xDF242665, 0xDFB6CF78
        WORD    0xE04918A5, 0xE0DB02A5, 0xE16C8E34, 0xE1FDBC06
        WORD    0xE28E8CD0, 0xE31F0144, 0xE3AF1A11, 0xE43ED7E6
        WORD    0xE4CE3B6E, 0xE55D4551, 0xE5EBF639, 0xE67A4EC8
        WORD    0xE7084FA4, 0xE795F96D, 0xE8234CC3, 0xE8B04A43
        WORD    0xE93CF289, 0xE9C9462E, 0xEA5545CB, 0xEAE0F1F7
        WORD    0xEB6C4B44, 0xEBF75247, 0xEC820791, 0xED0C6BB1
        WORD    0xED967F34, 0xEE2042A7, 0xEEA9B695, 0xEF32DB86
        WORD    0xEFBBB203, 0xF0443A91, 0xF0CC75B5, 0xF15463F2
        WORD    0xF1DC05C9, 0xF2635BBC, 0xF2EA6648, 0xF37125EB
        WORD    0xF3F79B22, 0xF47DC667, 0xF503A833, 0xF58940FF
        WORD    0xF60E9142, 0xF6939971, 0xF7185A01, 0xF79CD365
        WORD    0xF821060F, 0xF8A4F26F, 0xF92898F6, 0xF9ABFA12
        WORD    0xFA2F1630, 0xFAB1EDBD, 0xFB348123, 0xFBB6D0CD
        WORD    0xFC38DD23, 0xFCBAA68F, 0xFD3C2D75, 0xFDBD723D
        WORD    0xFE3E754C, 0xFEBF3704, 0xFF3FB7C9, 0xFFFFFFFF
