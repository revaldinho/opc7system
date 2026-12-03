        # sdtest.s - the SD card through the ROM's SD pack (opc7sys_sd.s; 03/12/2026, ../doc/storage.md
        # steps 1 and 2): SD INIT, then SD READ BLOCK for block 0, the partition table, and the first
        # block of its first partition, the FAT boot sector. Prints what it finds and halts; "FAIL <step>
        # <code>" if a step goes wrong: steps 1-5 SD INIT's (its r2: the byte that was wrong), 6 and 7
        # the reads (SD READ BLOCK's r2), 8 SD STATUS not as SD INIT said.
        #
        # Registers: r9 the step for FAIL, r10 a block number; links r13 (putc), r12 (the print routines).
        ORG     0x1000
        mov     r6, r0, s_title
        jsr     r12, r0, puts
        ljsr    r13, SD_INIT
        mov     r9, r2                          # SD INIT's step and byte
        bperm   r9, r9, 0x4441
        nc.mov  pc, r0, fail
        mov     r10, r1                         # the state
        ljsr    r13, SD_STATUS
        mov     r9, r0, 8
        mov     r2, r1
        cmp     r1, r10
        nz.mov  pc, r0, fail
        mov     r6, r0, s_ready
        jsr     r12, r0, puts
        and     r10, r0, 2                      # (a mov sets the flags: the default first, then compare)
        mov     r6, r0, s_sdhc
        cmp     r10, r0
        z.mov   r6, r0, s_sdsc
        jsr     r12, r0, puts

        mov     r9, r0, 6                       # block 0, the partition table
        mov     r10, r0
        jsr     r11, r0, rdblock
        mov     r1, r0, 510                     # the signature 0x55 0xAA
        jsr     r12, r0, getb
        mov     r2, r1
        cmp     r1, r0, 0x55
        nz.mov  pc, r0, fail
        mov     r1, r0, 511
        jsr     r12, r0, getb
        mov     r2, r1
        cmp     r1, r0, 0xAA
        nz.mov  pc, r0, fail
        mov     r6, r0, s_mbr
        jsr     r12, r0, puts
        mov     r1, r0, 450                     # the first entry's type (446 + 4)
        jsr     r12, r0, getb
        mov     r3, r0, 2
        jsr     r12, r0, puthex
        mov     r6, r0, s_from
        jsr     r12, r0, puts
        mov     r10, r0                         # its first block (446 + 8, 4 bytes little-endian)
        mov     r5, r0, 457
s5:     bperm   r10, r10, 0x2104                # r10 := r10 << 8, then the next byte down
        mov     r1, r5
        jsr     r12, r0, getb
        or      r10, r1
        sub     r5, r0, 1
        cmp     r5, r0, 454
        c.mov   pc, r0, s5
        mov     r1, r10
        mov     r3, r0, 8
        jsr     r12, r0, puthex
        mov     r1, r0, 10
        jsr     r13, r0, putc

        mov     r9, r0, 7                       # the partition's boot sector
        jsr     r11, r0, rdblock
        mov     r1, r0, 510
        jsr     r12, r0, getb
        mov     r2, r1
        cmp     r1, r0, 0x55
        nz.mov  pc, r0, fail
        mov     r6, r0, s_boot
        jsr     r12, r0, puts
        mov     r6, r0, 3                       # the OEM name, 8 bytes
        mov     r5, r0, 8
        jsr     r12, r0, putn
        mov     r1, r0, 32
        jsr     r13, r0, putc
        jsr     r12, r0, fat32                  # sectors a FAT (16-bit field): 0 means FAT32
        mov     r6, r0, 54                      # the FAT16 type string
        cmp     r1, r0
        z.mov   r6, r0, 82                      # or FAT32's
        mov     r5, r0, 8
        jsr     r12, r0, putn
        mov     r6, r0, s_label                 # and the volume label
        jsr     r12, r0, puts
        jsr     r12, r0, fat32
        mov     r6, r0, 43
        cmp     r1, r0
        z.mov   r6, r0, 71
        mov     r5, r0, 11
        jsr     r12, r0, putn
        mov     r1, r0, 10
        jsr     r13, r0, putc
        mov     r6, r0, s_pass
        jsr     r12, r0, puts
        halt    r0, r0

fail:   mov     r10, r2                         # the code
        mov     r6, r0, s_fail
        jsr     r12, r0, puts
        mov     r1, r9, 48
        jsr     r13, r0, putc
        mov     r1, r0, 32
        jsr     r13, r0, putc
        mov     r1, r10
        mov     r3, r0, 2
        cmp     r9, r0, 6                       # a read's code has 3 digits
        c.mov   r3, r0, 3
        jsr     r12, r0, puthex
        mov     r1, r0, 10
        jsr     r13, r0, putc
        halt    r0, r0

        # rdblock (link r11): block r10 into buf (SD READ BLOCK); FAIL if it fails
rdblock:
        mov     r1, r10
        mov     r2, r0, buf
        ljsr    r13, SD_READ_BLOCK
        nc.mov  pc, r0, fail
        mov     pc, r11
        # getb (link r12): r1 := byte r1 of buf (4 a word, the lowest first); uses r2, r3
getb:   mov     r2, r1
        lsr     r2, r2
        lsr     r2, r2
        ld      r3, r2, buf
        and     r1, r0, 3
gb_l:   sub     r1, r0, 1
        mi.mov  pc, r0, gb_d
        bperm   r3, r3, 0x4321
        mov     pc, r0, gb_l
gb_d:   and     r3, r0, 0xFF
        mov     r1, r3
        mov     pc, r12
        # fat32 (link r12): r1 := bytes 22 and 23 of buf, or'd (0: FAT32); uses r2, r3, r7
fat32:  mov     r7, r12
        mov     r1, r0, 22
        jsr     r12, r0, getb
        mov     r4, r1
        mov     r1, r0, 23
        jsr     r12, r0, getb
        or      r1, r4
        mov     pc, r7

        # putc (link r13): the character r1; uses r2 (SIO WRITE CHAR changes r1, r2 only)
putc:   lmov    pc, SIO_WRITE_CHAR
        # puts (link r12): the string at r6, a character a word, ending with 0; uses r1, r2, r6
puts:   ld      r1, r6
        z.mov   pc, r12
        jsr     r13, r0, putc
        add     r6, r0, 1
        mov     pc, r0, puts
        # putn (link r12): r5 bytes of buf from byte r6, unprintable ones as '.'; uses r1-r7
putn:   mov     r7, r12
pn_l:   mov     r1, r6
        jsr     r12, r0, getb
        cmp     r1, r0, 32
        nc.mov  r1, r0, 46
        cmp     r1, r0, 127
        c.mov   r1, r0, 46
        jsr     r13, r0, putc
        add     r6, r0, 1
        sub     r5, r0, 1
        nz.mov  pc, r0, pn_l
        mov     pc, r7
        # puthex (link r12): r1 as r3 hex digits; uses r1-r7
puthex: mov     r7, r1
        mov     r5, r3
ph_l:   sub     r5, r0, 1
        mi.mov  pc, r12
        mov     r1, r7                          # digit r5: (r7 >> 4 * r5) & 15
        mov     r6, r5
ph_s:   sub     r6, r0, 1
        mi.mov  pc, r0, ph_d
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        mov     pc, r0, ph_s
ph_d:   and     r1, r0, 15
        cmp     r1, r0, 10
        c.add   r1, r0, 7                       # A-F
        add     r1, r0, 48
        jsr     r13, r0, putc
        mov     pc, r0, ph_l

s_title: WORD   115, 100, 116, 101, 115, 116, 10, 0                                 # "sdtest\n"
s_ready: WORD   99, 97, 114, 100, 32, 114, 101, 97, 100, 121, 44, 32, 0           # "card ready, "
s_sdhc: WORD    83, 68, 72, 67, 10, 0                                             # "SDHC\n"
s_sdsc: WORD    83, 68, 83, 67, 10, 0                                             # "SDSC\n"
s_mbr:  WORD    77, 66, 82, 58, 32, 116, 121, 112, 101, 32, 0                     # "MBR: type "
s_from: WORD    32, 102, 114, 111, 109, 32, 98, 108, 111, 99, 107, 32, 0          # " from block "
s_boot: WORD    98, 111, 111, 116, 32, 115, 101, 99, 116, 111, 114, 58, 32, 0    # "boot sector: "
s_label: WORD   32, 108, 97, 98, 101, 108, 32, 0                                  # " label "
s_pass: WORD    80, 65, 83, 83, 10, 0                                             # "PASS\n"
s_fail: WORD    70, 65, 73, 76, 32, 0                                             # "FAIL "
buf:    WORD    0                               # (128 words, past the end)
