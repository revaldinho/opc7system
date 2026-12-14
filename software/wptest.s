        # wptest.s - test of the write protection of the tables' RAM (14/12/2026, MEM_PROT: opc7hsys.v's
        # I/O 0x32). With WP set (jb_init sets it), stores to 0x0000-0x1FFF are ignored: read back at once
        # (the data cache's store-load bypass), and again after the data cache is invalidated (from the
        # memory); the dropped flag is set, and cleared by writing 1 to bit 1. With WP clear they work.
        # A store just before the OUT that sets WP, or just after the OUT that clears it, is done; one
        # just after setting it is not. Restores what it changed. Prints PASS (or FAIL n) and halts.
        ORG     0x2000
        mov     r9, r0, 1                       # the check that failed
        in      r1, r0, MEM_PROT
        cmp     r1, r0, 1                       # WP on, nothing dropped yet
        nz.mov  pc, r0, fail
        ld      r10, r0, 0x0100                 # the words to try: the originals
        ld      r11, r0, 0x1FFF
        ld      r12, r0
        # protected: each store ignored, read back at once and from the memory
        mov     r9, r0, 2
        mov     r2, r10
        xor     r2, r0, -1
        sto     r2, r0, 0x0100
        ld      r1, r0, 0x0100                  # (the bypass of a word just stored)
        cmp     r1, r10
        nz.mov  pc, r0, fail
        mov     r9, r0, 3
        mov     r2, r11
        xor     r2, r0, -1
        sto     r2, r0, 0x1FFF                  # the last protected word
        ld      r1, r0, 0x1FFF
        cmp     r1, r11
        nz.mov  pc, r0, fail
        mov     r9, r0, 4
        mov     r2, r12
        xor     r2, r0, -1
        sto     r2, r0                          # 0: a null pointer's store
        ld      r1, r0
        cmp     r1, r12
        nz.mov  pc, r0, fail
        mov     r9, r0, 5
        jsr     r13, r0, reread                 # from the memory
        # the dropped flag (set when the store reaches the memory: wait for it)
        mov     r9, r0, 6
        mov     r3, r0, 1000
df_w:   in      r1, r0, MEM_PROT
        cmp     r1, r0, 3
        z.mov   pc, r0, df_ok
        sub     r3, r0, 1
        nz.mov  pc, r0, df_w
        mov     pc, r0, fail
df_ok:  mov     r9, r0, 7
        mov     r1, r0, 3                       # WP stays on, the flag cleared
        out     r1, r0, MEM_PROT
        in      r1, r0, MEM_PROT
        cmp     r1, r0, 1
        nz.mov  pc, r0, fail
        # WP off, and a store straight after the OUT: done
        mov     r9, r0, 8
        mov     r2, r10
        xor     r2, r0, -1
        out     r0, r0, MEM_PROT
        sto     r2, r0, 0x0100
        ld      r1, r0, 0x0100
        cmp     r1, r2
        nz.mov  pc, r0, fail
        # a store straight before setting WP: done; one straight after: ignored
        mov     r9, r0, 9
        mov     r3, r0, 1
        mov     r4, r11
        xor     r4, r0, -1
        sto     r4, r0, 0x1FFF
        out     r3, r0, MEM_PROT
        sto     r10, r0, 0x0100                 # (ignored: 0x0100 keeps r2)
        ld      r1, r0, 0x1FFF
        cmp     r1, r4
        nz.mov  pc, r0, fail
        mov     r9, r0, 10
        ld      r1, r0, 0x0100
        cmp     r1, r2
        nz.mov  pc, r0, fail
        mov     r9, r0, 11                      # and so in the memory
        mov     r1, r0, 2
        out     r1, r0, CACHE_CTL
        ld      r1, r0, 0x1FFF
        cmp     r1, r4
        nz.mov  pc, r0, fail
        ld      r1, r0, 0x0100
        cmp     r1, r2
        nz.mov  pc, r0, fail
        # restored, with WP off for it, then on, and the flag cleared
        mov     r9, r0, 12
        mov     r1, r0, 2
        out     r1, r0, MEM_PROT
        sto     r10, r0, 0x0100
        sto     r11, r0, 0x1FFF
        mov     r1, r0, 1
        out     r1, r0, MEM_PROT
        jsr     r13, r0, reread
        mov     r9, r0, 13
        in      r1, r0, MEM_PROT
        cmp     r1, r0, 1
        nz.mov  pc, r0, fail
        mov     r6, r0, s_pass
        mov     pc, r0, pr
fail:   mov     r6, r0, s_fail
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

        # reread (link r13): the data cache invalidated, the three words read from the memory: they must
        # be the originals (r10-r12); else to fail
reread: mov     r1, r0, 2
        out     r1, r0, CACHE_CTL
        ld      r1, r0, 0x0100
        cmp     r1, r10
        nz.mov  pc, r0, fail
        ld      r1, r0, 0x1FFF
        cmp     r1, r11
        nz.mov  pc, r0, fail
        ld      r1, r0
        cmp     r1, r12
        nz.mov  pc, r0, fail
        mov     pc, r13

        # puts (link r13): the string at r6, a character a word, ending with 0
puts:   mov     r7, r13
ps_l:   ld      r1, r6
        z.mov   pc, r7
        ljsr    r13, SIO_WRITE_CHAR
        add     r6, r0, 1
        mov     pc, r0, ps_l

s_pass: WORD    80, 65, 83, 83, 10, 0
s_fail: WORD    70, 65, 73, 76, 32, 0
s_nl:   WORD    10, 0
