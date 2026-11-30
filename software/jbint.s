        # jbint.s - test of the jump block's KL SET INTERRUPT (28/11/2026): a handler of the program's own
        # for timer 2 (source 2), called by the ROM's interrupt handler with r1 the source. Sets it, runs
        # timer 2 every 2000 cycles until the handler has counted 5 calls, then removes it; checks the
        # mask each time, and that source 1 (the tick) is refused. Prints PASS (or FAIL n) and halts.
        ORG     0x1000
        mov     r9, r0, 1                       # the check that failed
        mov     r1, r0, 2
        mov     r2, r0, handler
        ljsr    r13, KL_SET_INTERRUPT
        nc.mov  pc, r0, fail
        mov     r9, r0, 2
        cmp     r1, r0                          # there was no handler
        nz.mov  pc, r0, fail
        mov     r9, r0, 3
        in      r1, r0, INT_MASK
        cmp     r1, r0, 0x16                    # the tick, the keyboard and source 2
        nz.mov  pc, r0, fail
        mov     r1, r0, 2000
        out     r1, r0, TIM2_PERIOD
        mov     r1, r0, 1                       # run, periodic
        out     r1, r0, TIM2_CTL
        mov     r9, r0, 4
        in      r5, r0, TIM_CYCLES
wait:   ld      r1, r0, count
        cmp     r1, r0, 5
        c.mov   pc, r0, got                     # 5 calls
        in      r2, r0, TIM_CYCLES
        sub     r2, r5
        lmov    r3, 100000
        cmp     r2, r3
        nc.mov  pc, r0, wait
        mov     pc, r0, fail                    # not in 100000 cycles
got:    out     r0, r0, TIM2_CTL                # timer 2 stopped
        mov     r9, r0, 5
        ld      r1, r0, source
        cmp     r1, r0, 2
        nz.mov  pc, r0, fail
        mov     r9, r0, 6
        mov     r1, r0, 2
        mov     r2, r0
        ljsr    r13, KL_SET_INTERRUPT           # removed: r1 the old handler
        cmp     r1, r0, handler
        nz.mov  pc, r0, fail
        mov     r9, r0, 7
        in      r1, r0, INT_MASK
        cmp     r1, r0, 0x12                    # the tick and the keyboard
        nz.mov  pc, r0, fail
        mov     r9, r0, 8
        mov     r1, r0, 1
        mov     r2, r0, handler
        ljsr    r13, KL_SET_INTERRUPT           # the tick's source: refused, C clear
        c.mov   pc, r0, fail
        mov     r6, r0, s_pass
        mov     pc, r0, pr
fail:   mov     r6, r0, s_fail
        jsr     r13, r0, puts
        mov     r1, r9, 48                      # the check's number, as a digit
        ljsr    r13, SIO_WRITE_CHAR
        mov     r6, r0, s_nl
pr:     jsr     r13, r0, puts
        halt    r0, r0

        # puts (link r13): the string at r6, a character a word, ending with 0
puts:   mov     r7, r13
ps_l:   ld      r1, r6
        z.mov   pc, r7
        ljsr    r13, SIO_WRITE_CHAR
        add     r6, r0, 1
        mov     pc, r0, ps_l

        # the handler: count the call, clear timer 2's event (bit 2 of the pending register)
handler:
        sto     r1, r0, source
        mov     r1, r0, 4
        out     r1, r0, INT_PEND
        ld      r1, r0, count
        add     r1, r0, 1
        sto     r1, r0, count
        mov     pc, r13

count:  WORD    0
source: WORD    0
s_pass: WORD    80, 65, 83, 83, 10, 0
s_fail: WORD    70, 65, 73, 76, 32, 0
s_nl:   WORD    10, 0
