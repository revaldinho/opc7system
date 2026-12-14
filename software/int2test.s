        # int2test.s - test of the CPU's second interrupt line (int_b[1], 14/12/2026): KL SET INTERRUPT's
        # source 8, its enable (INT2_CTL, I/O 0x33) and its vector in RAM (INT2_V). sys_tb.v drives the
        # line from GPIO output bit 30 (set: wanted), so the program raises it and the handler clears it.
        # 1. A handler set: the line enabled; raised, the handler runs once with r1 8, and the program
        #    goes on.  2. The handler removed: the line disabled; raised, nothing runs, and INT2_CTL shows
        #    it wanted.  3. A raw handler through INT2_V, the line enabled by hand.  4. No handler at all:
        #    the ROM's handler disables the line.  Prints PASS (or FAIL n) and halts.
        EQU     GPIO_OUT, 0x11
        EQU     WANT, 0x4000                    # GPIO bit 30 (movt: the top half)
        ORG     0x2000
        lld     r1, INT2_V                      # the ROM's handler, for check 11
        sto     r1, r0, int2_rom
        mov     r9, r0, 1                       # the check that failed
        in      r1, r0, INT2_CTL
        cmp     r1, r0                          # off at g, not wanted
        nz.mov  pc, r0, fail
        mov     r9, r0, 2
        mov     r1, r0, 8
        mov     r2, r0, handler
        ljsr    r13, KL_SET_INTERRUPT
        nc.mov  pc, r0, fail
        cmp     r1, r0                          # no handler before
        nz.mov  pc, r0, fail
        mov     r9, r0, 3
        in      r1, r0, INT2_CTL
        cmp     r1, r0, 1                       # enabled
        nz.mov  pc, r0, fail
        # raised: the handler runs, clears it
        mov     r9, r0, 4
        mov     r1, r0
        movt    r1, r0, WANT
        out     r1, r0, GPIO_OUT
        jsr     r13, r0, wait                   # count 1
        cmp     r1, r0, 1
        nz.mov  pc, r0, fail
        mov     r9, r0, 5
        ld      r1, r0, source
        cmp     r1, r0, 8
        nz.mov  pc, r0, fail
        mov     r9, r0, 6
        in      r1, r0, INT2_CTL                # still enabled, no longer wanted
        cmp     r1, r0, 1
        nz.mov  pc, r0, fail
        # removed: raised, nothing runs
        mov     r9, r0, 7
        mov     r1, r0, 8
        mov     r2, r0
        ljsr    r13, KL_SET_INTERRUPT
        cmp     r1, r0, handler
        nz.mov  pc, r0, fail
        mov     r1, r0
        movt    r1, r0, WANT
        out     r1, r0, GPIO_OUT
        jsr     r13, r0, wait                   # (times out)
        cmp     r1, r0, 1
        nz.mov  pc, r0, fail
        mov     r9, r0, 8
        in      r1, r0, INT2_CTL                # disabled, wanted
        cmp     r1, r0, 2
        nz.mov  pc, r0, fail
        # a raw handler through INT2_V: enabled by hand, it runs (the line still wanted)
        mov     r9, r0, 9
        mov     r1, r0, raw
        lsto    r1, INT2_V
        mov     r1, r0, 1
        out     r1, r0, INT2_CTL
        jsr     r13, r0, wait
        cmp     r1, r0, 2
        nz.mov  pc, r0, fail
        mov     r9, r0, 10
        in      r1, r0, INT2_CTL                # cleared by it
        cmp     r1, r0, 1
        nz.mov  pc, r0, fail
        # no handler: the ROM's handler disables the line
        mov     r9, r0, 11
        lmov    r1, int2_rom                    # (the ROM's: put back, as the loader's g does)
        ld      r1, r1
        lsto    r1, INT2_V
        mov     r1, r0
        movt    r1, r0, WANT
        out     r1, r0, GPIO_OUT
        jsr     r13, r0, wait                   # (times out: nothing counts)
        cmp     r1, r0, 2
        nz.mov  pc, r0, fail
        mov     r9, r0, 12
        in      r1, r0, INT2_CTL                # disabled, still wanted
        cmp     r1, r0, 2
        nz.mov  pc, r0, fail
        out     r0, r0, GPIO_OUT
        mov     r6, r0, s_pass
        mov     pc, r0, pr
fail:   out     r0, r0, GPIO_OUT
        mov     r6, r0, s_fail
        jsr     r13, r0, puts
        mov     r1, r9
        cmp     r1, r0, 10
        c.mov   pc, r0, two
        add     r1, r0, 48                      # the check's number in decimal
        ljsr    r13, SIO_WRITE_CHAR
        mov     pc, r0, nl
two:    sub     r1, r0, 10
        PUSH    (r1)
        mov     r1, r0, 49
        ljsr    r13, SIO_WRITE_CHAR
        POP     (r1)
        add     r1, r0, 48
        ljsr    r13, SIO_WRITE_CHAR
nl:     mov     r6, r0, s_nl
pr:     jsr     r13, r0, puts
        halt    r0, r0

        # wait (link r13): r1 := the count, once it changes or after 2000 cycles
wait:   ld      r2, r0, count
        in      r3, r0, TIM_CYCLES
w_l:    ld      r1, r0, count
        cmp     r1, r2
        nz.mov  pc, r13
        in      r4, r0, TIM_CYCLES
        sub     r4, r3
        cmp     r4, r0, 2000
        c.mov   pc, r13
        mov     pc, r0, w_l

        # the program's handler (source 8, link r13): count the call, clear the line at its "device"
handler:
        sto     r1, r0, source
        out     r0, r0, GPIO_OUT
        ld      r1, r0, count
        add     r1, r0, 1
        sto     r1, r0, count
        mov     pc, r13

        # a raw handler, through INT2_V: keeps every register, ends rti
raw:    PUSH    (r1)
        out     r0, r0, GPIO_OUT
        ld      r1, r0, count
        add     r1, r0, 1
        sto     r1, r0, count
        POP     (r1)
        rti     pc, pc

        # puts (link r13): the string at r6, a character a word, ending with 0
puts:   mov     r7, r13
ps_l:   ld      r1, r6
        z.mov   pc, r7
        ljsr    r13, SIO_WRITE_CHAR
        add     r6, r0, 1
        mov     pc, r0, ps_l

int2_rom: WORD  0                               # INT2_V as the program found it (the ROM's handler)
count:  WORD    0
source: WORD    0
s_pass: WORD    80, 65, 83, 83, 10, 0
s_fail: WORD    70, 65, 73, 76, 32, 0
s_nl:   WORD    10, 0
