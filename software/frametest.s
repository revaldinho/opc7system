        # frametest.s - test of the display's frame in I/O space, from the CPU (24/11/2026): every word and
        # byte of it, the control register, and IN and OUT mixed with loads, stores, other I/O and
        # predicates. Needs a system with VIDEO 1 (VIDEO=1 sysrun.sh frametest). Prints PASS, or F and the
        # letter of the part that failed. An IN is used at once wherever it can be, as it makes the pipeline
        # wait. The frame is left as the last part wrote it.
        ORG     0x2000
        mov     r1, r0
        lmov    r2, 0x12345
        lmov    r3, 0x54321
        movt    r3, r0, 0x0123
        # A: words, written and read back, with a value that changes every word
aw:     out     r2, r1, 0x1000
        add     r2, r3
        add     r1, r0, 1
        cmp     r1, r0, 0x1000
        nz.mov  pc, r0, aw
        mov     r1, r0
        lmov    r2, 0x12345
ar:     in      r4, r1, 0x1000
        mov     r5, r0, 65                      # A
        cmp     r4, r2
        nz.lmov pc, fail
        add     r2, r3
        add     r1, r0, 1
        cmp     r1, r0, 0x1000
        nz.mov  pc, r0, ar
        # B: bytes (the rest of the register is junk), read back by bytes
        mov     r1, r0
        lmov    r2, 0x00003
        lmov    r3, 0x0107
        movt    r3, r0, 0x0101
bw:     out     r2, r1, 0x4000
        add     r2, r3
        add     r1, r0, 1
        cmp     r1, r0, 0x4000
        nz.mov  pc, r0, bw
        mov     r1, r0
        lmov    r2, 0x00003
br:     in      r4, r1, 0x4000
        bperm   r6, r2, 0x4440
        mov     r5, r0, 66                      # B
        cmp     r4, r6
        nz.lmov pc, fail
        add     r2, r3
        add     r1, r0, 1
        cmp     r1, r0, 0x4000
        nz.mov  pc, r0, br
        # C: the same bytes read by words: the first byte is the word's top byte
        mov     r1, r0
        lmov    r2, 0x00003
cr:     mov     r6, r0
        mov     r7, r0, 4
cb:     bperm   r6, r6, 0x2104
        bperm   r5, r2, 0x4440
        or      r6, r5
        add     r2, r3
        sub     r7, r0, 1
        nz.mov  pc, r0, cb
        in      r4, r1, 0x1000
        mov     r5, r0, 67                      # C
        cmp     r4, r6
        nz.lmov pc, fail
        add     r1, r0, 1
        cmp     r1, r0, 0x1000
        nz.mov  pc, r0, cr
        # D: a byte written changes only its own byte of a word
        lmov    r2, 0x34567
        movt    r2, r0, 0x89AB                  # 0x89AB4567
        out     r2, r0, 0x1234
        mov     r4, r0, 0xEE
        out     r4, r0, 0x48D1                  # word 0x234, byte 1: 0x4000 + 4 * 0x234 + 1
        in      r4, r0, 0x1234
        lmov    r6, 0x04567
        movt    r6, r0, 0x89EE
        mov     r5, r0, 68                      # D
        cmp     r4, r6
        nz.lmov pc, fail
        # E: INs back to back, and in among loads, stores and the UART's status
        mov     r8, r0, 0x1111
        mov     r9, r0, 0x2222
        out     r8, r0, 0x1000
        out     r9, r0, 0x1FFF
        lmov    r10, 0x40000                    # some memory
        sto     r9, r10
        sto     r8, r10, 1
        in      r4, r0, 0x1000
        in      r5, r0, 0x1FFF
        in      r6, r0, 0x1000
        ld      r7, r10
        in      r11, r0, 0x1FFF
        ld      r12, r10, 1
        mov     r1, r0, 69                      # E
        cmp     r4, r8
        nz.lmov pc, fail1
        cmp     r5, r9
        nz.lmov pc, fail1
        cmp     r6, r8
        nz.lmov pc, fail1
        cmp     r7, r9
        nz.lmov pc, fail1
        cmp     r11, r9
        nz.lmov pc, fail1
        cmp     r12, r8
        nz.lmov pc, fail1
        in      r4, r0, 0x1000                  # and the UART's status between
        in      r5, r0, 0x00
        in      r6, r0, 0x1FFF
        cmp     r4, r8
        nz.lmov pc, fail1
        cmp     r6, r9
        nz.lmov pc, fail1
        and     r5, r0, 0x01
        z.lmov  pc, fail1                       # room in the TX FIFO
        # F: out then in of the same word, the loop's count from a load
        mov     r1, r0, 200
        sto     r1, r10, 2
        mov     r2, r0, 7
fl:     out     r2, r1, 0x1100
        in      r4, r1, 0x1100
        mov     r5, r0, 70                      # F
        sub     r4, r2
        nz.lmov pc, fail
        add     r2, r2, 13
        ld      r3, r10, 2
        sub     r3, r0, 1
        sto     r3, r10, 2
        ld      r1, r10, 2
        cmp     r1, r0
        nz.mov  pc, r0, fl
        # G: predicated: a failed one does nothing
        mov     r4, r0, 0x55
        mov     r6, r0, 0x66
        out     r4, r0, 0x1300
        cmp     r4, r0, 0x55                    # Z set
        nz.out  r6, r0, 0x1300
        z.in    r7, r0, 0x1300
        mov     r5, r0, 71                      # G
        cmp     r7, r0, 0x55
        nz.lmov pc, fail
        mov     r7, r0, 0x77
        cmp     r4, r0, 0x55
        nz.in   r7, r0, 0x1300
        cmp     r7, r0, 0x77
        nz.lmov pc, fail
        cmp     r4, r0, 0x55
        z.out   r6, r0, 0x1300
        in      r7, r0, 0x1300
        cmp     r7, r0, 0x66
        nz.lmov pc, fail
        # H: the control register (bit 31 is the blanking), as the loader leaves it, and its writable bits
        mov     r5, r0, 72                      # H
        in      r4, r0, 0x40
        lmov    r3, 0x7FFFF
        movt    r3, r0, 0x7FFF
        and     r4, r3
        cmp     r4, r0, 0x0073
        nz.lmov pc, fail
        mov     r2, r0, -1
        out     r2, r0, 0x40
        in      r4, r0, 0x40
        and     r4, r3
        cmp     r4, r0, 0x7773
        nz.lmov pc, fail
        mov     r2, r0, 0x0071
        out     r2, r0, 0x40
        # I: addresses that aren't decoded read 0, and writing them changes nothing
        mov     r5, r0, 73                      # I
        lmov    r8, 0x13579
        out     r8, r0, 0x1000
        mov     r9, r0, 0x7BCD
        out     r9, r0, 0x2000
        out     r9, r0, 0x3000
        out     r9, r0, 0x0FFF
        out     r9, r0, 0x0041
        in      r3, r0, 0x46                    # (with the ULX3S's colour display these two are decoded:
        cmp     r3, r0                          # it says so here, where the other reads 0)
        z.out   r9, r0, -0x8000                 # 0x8000
        z.out   r9, r0, -1                      # 0xFFFF
        in      r4, r0, 0x2000
        cmp     r4, r0
        nz.lmov pc, fail
        in      r4, r0, 0x3FFF
        cmp     r4, r0
        nz.lmov pc, fail
        in      r4, r0, 0x0FFF
        cmp     r4, r0
        nz.lmov pc, fail
        mov     r4, r0
        cmp     r3, r0
        z.in    r4, r0, -0x8000
        cmp     r4, r0
        nz.lmov pc, fail
        mov     r4, r0
        cmp     r3, r0
        z.in    r4, r0, -1
        cmp     r4, r0
        nz.lmov pc, fail
        in      r4, r0, 0x1000
        cmp     r4, r8
        nz.lmov pc, fail
        in      r4, r0, 0x1FFF
        cmp     r4, r0, 0x2222
        nz.lmov pc, fail
        # all passed
        mov     r1, r0, 80                      # P
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 65
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 83
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 83
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 10
        ljsr    r13, SIO_WRITE_CHAR
        halt    r0, r0
fail1:  mov     r5, r1
fail:   mov     r1, r0, 70                      # F
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r5
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 10
        ljsr    r13, SIO_WRITE_CHAR
        halt    r0, r0
