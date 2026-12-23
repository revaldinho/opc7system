        # jshadow.s - a predicted backward jump whose condition comes from a load that misses the data cache
        # (23/12/2026): the jump must not be taken, and the store at its target must not happen. Prints PASS,
        # or FAIL and the word the store overwrote.
        ORG     0x2000
        lmov    pc, start
tgt:    sto     r0, r3                  # the target: never run (the jump's condition fails)
        mov     r5, r0, 1
        lmov    pc, report
start:  lmov    r3, 0x40000             # the word the target's store would clear
        lmov    r2, 0x41234
        sto     r2, r3
        lmov    r1, 0x40100             # a nonzero word, read after the cache is emptied
        sto     r2, r1
        mov     r6, r0, 50              # (a while for the write buffer to empty)
wt:     sub     r6, r0, 1
        nz.lmov pc, wt
        mov     r5, r0
        mov     r2, r0, 2
        out     r2, r0, 0x30            # invalidate the data cache
        ld      r1, r1                  # a miss: Z clear when it arrives
        z.lmov  pc, tgt                 # backward: predicted taken
        mov     r5, r0
report: ld      r4, r3
        lmov    r2, 0x41234
        cmp     r4, r2
        nz.lmov pc, bad
        cmp     r5, r0
        nz.lmov pc, bad
        mov     r1, r0, 80              # PASS
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 65
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 83
        ljsr    r13, SIO_WRITE_CHAR
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 10
        ljsr    r13, SIO_WRITE_CHAR
        halt    r0, r0
bad:    mov     r1, r0, 70              # FAIL
        ljsr    r13, SIO_WRITE_CHAR
        mov     r1, r0, 10
        ljsr    r13, SIO_WRITE_CHAR
        halt    r0, r0
