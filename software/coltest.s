        # coltest.s - test of the colour display's ports from the CPU (21/12/2026; opc7_video_col.v, doc/colour.md):
        # what depends on the CPU's timing, as hardware/video_col_tb.v tests the rest. OUTs one after another whose pen
        # reads first (EOR), straight after the pen is set, and an IN straight after them. Needs a system with VIDEO 2.
        # Prints PASS, or F and the letter of the part that failed.
        ORG     0x2000
        mov     r5, r0, 65                      # A: the display is there: 64 KB or more, 8 modes
        in      r4, r0, 0x46
        and     r4, r0, 0xFF
        cmp     r4, r0, 8
        nz.lmov pc, fail
        lmov    r12, tab                        # B: in modes of 1, 4 and 2 bits a pixel
        mov     r5, r0, 66
modes:  ld      r1, r12
        cmp     r1, r0, -1
        z.lmov  pc, start
        out     r1, r0, 0x42
        ld      r2, r12, 1                      # the bits of eight pixels
        out     r0, r0, 0x43                    # the pixels themselves
        lmov    r3, 0x05678
        movt    r3, r0, 0x1234
        and     r3, r2
        out     r3, r0, -0x7F9C                 # 0x8064
        out     r3, r0, -0x7F9B
        out     r3, r0, -0x7F9A
        out     r3, r0, -0x7F99
        lmov    r6, 0x0000F
        movt    r6, r0, 0x0032
        mov     r7, r0, 0xFF
        out     r6, r0, 0x43                    # EOR with every bit, in all eight pixels
        out     r7, r0, -0x7F9C
        out     r7, r0, -0x7F9B
        out     r7, r0, -0x7F9C
        out     r7, r0, -0x7F9C
        out     r7, r0, -0x7F9A
        out     r7, r0, -0x7F9B
        in      r8, r0, -0x7F9B                 # twice: as it was
        in      r9, r0, -0x7F9C                 # three times
        in      r10, r0, -0x7F9A                # once
        in      r11, r0, -0x7F99                # not at all
        cmp     r8, r3
        nz.lmov pc, fail
        cmp     r11, r3
        nz.lmov pc, fail
        mov     r4, r3
        xor     r4, r2
        cmp     r9, r4
        nz.lmov pc, fail
        cmp     r10, r4
        nz.lmov pc, fail
        # EOR, and at once the pen set to store, and stored: neither upsets the other
        mov     r1, r0
        movt    r1, r0, 2                       # pen 0, the pen only, store
        out     r7, r0, -0x7F99                 # EOR
        out     r1, r0, 0x43
        out     r7, r0, -0x7F9A                 # to pen 0
        in      r8, r0, -0x7F99
        in      r9, r0, -0x7F9A
        cmp     r8, r4
        nz.lmov pc, fail
        cmp     r9, r0
        nz.lmov pc, fail
        add     r12, r0, 2
        lmov    pc, modes
tab:    WORD    0, 0xFF, 1, 0xFFFFFFFF, 6, 0xFFFF, -1
start:  mov     r5, r0, 67                      # C: the drawing start, and both colours, with 4 bits a pixel
        mov     r1, r0, 1
        out     r1, r0, 0x42
        lmov    r6, 0x00C03
        movt    r6, r0, 0x0001
        out     r6, r0, 0x43
        mov     r1, r0, 10
        out     r1, r0, 0x47
        mov     r7, r0, 0xA5
        out     r7, r0, -0x7FA6                 # 0x805A, 10 before 0x8064
        out     r0, r0, 0x47
        in      r4, r0, -0x7F9C
        lmov    r3, 0x0C3C3
        movt    r3, r0, 0x3C3C
        cmp     r4, r3
        nz.lmov pc, fail
        mov     r5, r0, 68                      # D: the inks, INs back to back, a load between
        mov     r1, r0, 0x0F5A
        mov     r2, r0, 0x00A5
        out     r1, r0, 0xA7
        out     r2, r0, 0xBF
        in      r3, r0, 0xA7
        in      r4, r0, 0xBF
        ld      r6, r0, tab
        in      r7, r0, 0xA7
        cmp     r3, r1
        nz.lmov pc, fail
        cmp     r4, r2
        nz.lmov pc, fail
        cmp     r7, r1
        nz.lmov pc, fail
        cmp     r6, r0
        nz.lmov pc, fail
        out     r0, r0, 0x42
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
fail:   mov     r1, r0, 70                      # F
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r5
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 10
        ljsr    r13, SIO_WRITE_CHAR
        halt    r0, r0
