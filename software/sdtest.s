        # sdtest.s - the SD card through the SPI master (03/12/2026, ../doc/storage.md step 1): its start-up
        # in SPI mode (80 clocks, CMD0, CMD8, ACMD41 until ready, CMD58), then at the fast clock block 0,
        # the partition table, and the first block of its first partition, the FAT boot sector. Prints
        # what it finds and halts; "FAIL <step> <byte>" if a step goes wrong (the byte it got). The driver here is for this test;
        # the ROM's SD pack (step 2) will take its place.
        #
        # Registers: r1 a byte, r2 scratch (xfer), r3 command argument / counts, r4 CRC, r5-r7 scratch,
        # r8 the buffer pointer, r9 the step for FAIL, r10 a block number; links r13 (xfer, putc),
        # r12 (cmd, the print routines), r11 (rdblock).
        EQU     FAST_DIV, 1                     # the fast clock's divider: clk / (2 * (FAST_DIV + 1))
        ORG     0x1000
        mov     r6, r0, s_title
        jsr     r12, r0, puts
        mov     r9, r0, 1                       # step 1: CMD0
        lmov    r1, 0x6400                      # divider 100 (about 400 kHz), chip select off
        out     r1, r0, SPI_CTL
        mov     r3, r0, 10                      # 80 clocks with chip select off
s1:     mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        sub     r3, r0, 1
        nz.mov  pc, r0, s1
        lmov    r1, 0x6402                      # chip select on
        out     r1, r0, SPI_CTL
        mov     r10, r0, 10                     # CMD0 until the card answers 0x01: its first answer can
s1c:    mov     r1, r0, 0                       # be out of step, as it is only switching to SPI mode
        mov     r3, r0                          # (argument 0, CRC 0x95)
        mov     r4, r0, 0x95
        jsr     r12, r0, cmd
        cmp     r1, r0, 0x01
        z.mov   pc, r0, s1d
        sub     r10, r0, 1
        nz.mov  pc, r0, s1c
        mov     pc, r0, fail
s1d:
        mov     r9, r0, 2                       # step 2: CMD8, the check pattern 0x1AA, CRC 0x87
        mov     r1, r0, 8
        mov     r3, r0, 0x1AA
        mov     r4, r0, 0x87
        jsr     r12, r0, cmd
        cmp     r1, r0, 0x01
        nz.mov  pc, r0, fail
        mov     r5, r0, 4                       # the R7's other 4 bytes: the last the pattern 0xAA
s2:     mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        sub     r5, r0, 1
        nz.mov  pc, r0, s2
        cmp     r1, r0, 0xAA
        nz.mov  pc, r0, fail
        mov     r9, r0, 3                       # step 3: CMD55 and ACMD41 (HCS) until ready
        lmov    r10, 2000
s3:     mov     r1, r0, 55
        mov     r3, r0
        mov     r4, r0, 0x01
        jsr     r12, r0, cmd
        mov     r1, r0, 41
        mov     r3, r0
        movt    r3, r0, 0x4000
        mov     r4, r0, 0x01
        jsr     r12, r0, cmd
        cmp     r1, r0
        z.mov   pc, r0, s3d
        sub     r10, r0, 1
        nz.mov  pc, r0, s3
        mov     pc, r0, fail
s3d:    mov     r9, r0, 4                       # step 4: CMD58, the OCR: CCS (bit 30) for SDHC
        mov     r1, r0, 58
        mov     r3, r0
        mov     r4, r0, 0x01
        jsr     r12, r0, cmd
        cmp     r1, r0
        nz.mov  pc, r0, fail
        mov     r1, r0, 0xFF
        jsr     r13, r0, xfer                   # OCR byte 3: bit 7 power up done, bit 6 CCS
        mov     r5, r1
        mov     r6, r0, 3
s4:     mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        sub     r6, r0, 1
        nz.mov  pc, r0, s4
        mov     r1, r0, FAST_DIV * 256          # chip select off, the fast clock
        out     r1, r0, SPI_CTL
        mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        mov     r6, r0, s_ready
        jsr     r12, r0, puts
        and     r5, r0, 0x40                    # (a mov sets the flags: the default first, then compare)
        mov     r6, r0, s_sdhc
        cmp     r5, r0
        z.mov   r6, r0, s_sdsc
        jsr     r12, r0, puts

        mov     r9, r0, 5                       # step 5: block 0, the partition table
        mov     r10, r0
        jsr     r11, r0, rdblock
        ld      r1, r0, buf + 510               # the signature 0x55 0xAA
        ld      r2, r0, buf + 511
        cmp     r1, r0, 0x55
        nz.mov  pc, r0, fail
        cmp     r2, r0, 0xAA
        nz.mov  pc, r0, fail
        mov     r6, r0, s_mbr
        jsr     r12, r0, puts
        ld      r1, r0, buf + 450               # the first entry's type (446 + 4)
        mov     r3, r0, 2
        jsr     r12, r0, puthex
        mov     r6, r0, s_from
        jsr     r12, r0, puts
        mov     r10, r0                         # its first block (446 + 8, 4 bytes little-endian)
        mov     r5, r0, 3
s5:     add     r10, r10                        # r10 := r10 << 8, then the next byte down
        add     r10, r10
        add     r10, r10
        add     r10, r10
        add     r10, r10
        add     r10, r10
        add     r10, r10
        add     r10, r10
        ld      r1, r5, buf + 454
        or      r10, r1
        sub     r5, r0, 1
        pl.mov  pc, r0, s5
        mov     r1, r10
        mov     r3, r0, 8
        jsr     r12, r0, puthex
        mov     r1, r0, 10
        jsr     r13, r0, putc

        mov     r9, r0, 6                       # step 6: the partition's boot sector
        jsr     r11, r0, rdblock
        ld      r1, r0, buf + 510
        cmp     r1, r0, 0x55
        nz.mov  pc, r0, fail
        mov     r6, r0, s_boot
        jsr     r12, r0, puts
        mov     r6, r0, buf + 3                 # the OEM name, 8 bytes
        mov     r5, r0, 8
        jsr     r12, r0, putn
        mov     r1, r0, 32
        jsr     r13, r0, putc
        ld      r1, r0, buf + 22                # sectors a FAT (16-bit field): 0 means FAT32
        ld      r2, r0, buf + 23
        or      r1, r2
        mov     r6, r0, buf + 54                # the FAT16 type string
        cmp     r1, r0
        z.mov   r6, r0, buf + 82                # or FAT32's
        mov     r5, r0, 8
        jsr     r12, r0, putn
        mov     r6, r0, s_label                 # and the volume label
        jsr     r12, r0, puts
        ld      r1, r0, buf + 22
        ld      r2, r0, buf + 23
        or      r1, r2
        mov     r6, r0, buf + 43
        cmp     r1, r0
        z.mov   r6, r0, buf + 71
        mov     r5, r0, 11
        jsr     r12, r0, putn
        mov     r1, r0, 10
        jsr     r13, r0, putc
        mov     r6, r0, s_pass
        jsr     r12, r0, puts
        halt    r0, r0

fail:   mov     r10, r1                         # the byte that was wrong
        mov     r6, r0, s_fail
        jsr     r12, r0, puts
        mov     r1, r9, 48
        jsr     r13, r0, putc
        mov     r1, r0, 32
        jsr     r13, r0, putc
        mov     r1, r10
        mov     r3, r0, 2
        jsr     r12, r0, puthex
        mov     r1, r0, 10
        jsr     r13, r0, putc
        halt    r0, r0

        # xfer (link r13): r1 a byte out, r1 := the byte in; uses r2
xfer:   out     r1, r0, SPI_DATA
xf_l:   in      r2, r0, SPI_CTL
        and     r2, r0, 1
        nz.mov  pc, r0, xf_l
        in      r1, r0, SPI_DATA
        mov     pc, r13

        # cmd (link r12): command r1 (0-63), argument r3, CRC byte r4 (the end bit included); r1 := the R1
        # answer, the first byte other than 0xFF within 8; uses r2, r5, r7. First, idle clocks until the
        # card returns 0xFF (at least one byte: a card needs 8 clocks after chip select falls and after a
        # response before the next command, or it loses its byte alignment)
cmd:    mov     r7, r1
        lmov    r5, 50000
cm_w:   mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        cmp     r1, r0, 0xFF
        z.mov   pc, r0, cm_c
        sub     r5, r0, 1
        nz.mov  pc, r0, cm_w
cm_c:   mov     r1, r7
        or      r1, r0, 0x40
        jsr     r13, r0, xfer
        mov     r5, r0, 3                       # the argument, most significant byte first
cm_a:   mov     r1, r3
        mov     r7, r5
cm_s:   sub     r7, r0, 1                       # r1 := r3 >> (8 * r5)
        mi.mov  pc, r0, cm_b
        bperm   r1, r1, 0x4321
        mov     pc, r0, cm_s
cm_b:   and     r1, r0, 0xFF
        jsr     r13, r0, xfer
        sub     r5, r0, 1
        pl.mov  pc, r0, cm_a
        mov     r1, r4
        jsr     r13, r0, xfer
        mov     r5, r0, 8
cm_r:   mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        cmp     r1, r0, 0xFF
        nz.mov  pc, r12
        sub     r5, r0, 1
        nz.mov  pc, r0, cm_r
        mov     pc, r12

        # rdblock (link r11): block r10 into buf, a byte a word; FAIL if the card says no or no data comes.
        # uses r1-r8; chip select on for it, off after
rdblock:
        mov     r1, r0, FAST_DIV * 256 + 2      # chip select on, the fast clock
        out     r1, r0, SPI_CTL
        mov     r1, r0, 17
        mov     r3, r10
        mov     r4, r0, 0x01
        jsr     r12, r0, cmd
        cmp     r1, r0
        nz.mov  pc, r0, fail
        lmov    r5, 10000                       # the data token, 0xFE
rb_t:   mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        cmp     r1, r0, 0xFE
        z.mov   pc, r0, rb_d
        sub     r5, r0, 1
        nz.mov  pc, r0, rb_t
        mov     pc, r0, fail
rb_d:   mov     r8, r0, buf
        lmov    r5, 512
rb_l:   mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        sto     r1, r8
        add     r8, r0, 1
        sub     r5, r0, 1
        nz.mov  pc, r0, rb_l
        mov     r1, r0, 0xFF                    # the CRC, 2 bytes
        jsr     r13, r0, xfer
        mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        mov     r1, r0, FAST_DIV * 256          # chip select off, a byte of clocks after
        out     r1, r0, SPI_CTL
        mov     r1, r0, 0xFF
        jsr     r13, r0, xfer
        mov     pc, r11

        # putc (link r13): the character r1; uses r2 (SIO WRITE CHAR changes r1, r2 only)
putc:   lmov    pc, SIO_WRITE_CHAR
        # puts (link r12): the string at r6, a character a word, ending with 0; uses r1, r2, r6
puts:   ld      r1, r6
        z.mov   pc, r12
        jsr     r13, r0, putc
        add     r6, r0, 1
        mov     pc, r0, puts
        # putn (link r12): r5 characters (bytes a word) from r6, unprintable ones as '.'
putn:   ld      r1, r6
        cmp     r1, r0, 32
        nc.mov  r1, r0, 46
        cmp     r1, r0, 127
        c.mov   r1, r0, 46
        jsr     r13, r0, putc
        add     r6, r0, 1
        sub     r5, r0, 1
        nz.mov  pc, r0, putn
        mov     pc, r12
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
buf:    WORD    0
