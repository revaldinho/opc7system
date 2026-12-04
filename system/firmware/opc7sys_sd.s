        # opc7sys_sd.s - the jump block's SD pack (03/12/2026; ../../doc/storage.md, ../../doc/jumpblock.md):
        # the TF slot's card in SPI mode, through the SPI master (opc7_spi.v, I/O 0x80-0x81). From the
        # driver that software/sdtest.s proved on the board, with what the real card taught it: idle
        # clocks (0xFF back) before every command, CMD0 repeated until the card answers 0x01.
        #
        # SD INIT        r1 := the state (as SD STATUS), C set; no card or it failed: r1 0, C clear, r2 where:
        #                step * 256 + the byte that was wrong (1 CMD0, 2 CMD8, 3 ACMD41, 4 CMD58, 5 CMD16)
        # SD READ BLOCK  r1 a block number, r2 an address: the block's 512 bytes there as 128 words, in
        #                BCPL's byte order (its byte 0 in bits 7-0 of the first word, so buf%i is byte i);
        #                r1 1, C set; failed: r1 0, C clear, r2 the error: 0 card not started, 0x1nn the
        #                command's R1, 0x2nn an error token, 0x300 no data in time
        # SD WRITE BLOCK r1 a block number, r2 an address: its 128 words written as the block (as SD READ
        #                BLOCK's order); r1 1, C set once the card has finished; failed: r1 0, C clear, r2
        #                the error: 0 card not started, 0x1nn the command's R1, 0x2nn the data response
        #                (not 0bxxx00101, accepted), 0x300 still busy after about half a second
        # SD STATUS      r1 := the state: 0 not started, else bit 0 ready, bit 1 SDHC (block addresses;
        #                SDSC cards take byte addresses, which SD READ BLOCK makes from the block number),
        #                bit 2 a version 2 card
        #
        # The state is SD_STATE (0xFFF07): cleared at reset, kept at the loader's g. A card is started at
        # about 400 kHz, then read at 20 MHz (81 MHz / 4). The calls change r1-r7 and the flags only (r8-r10
        # are saved on the stack where used). Internal links: r6 sd_xfer, r5 sd_cmd.

        EQU     SD_SLOW, 0x6400        # SPI_CTL: divider 100 (about 400 kHz), chip select off (+2: on)
        EQU     SD_FAST, 0x0100        # divider 1 (about 20 MHz)

        # sd_xfer (link r6): r1 a byte out, r1 := the byte in; uses r2
sd_xfer:
        out     r1, r0, SPI_DATA
sx_l:   in      r2, r0, SPI_CTL
        and     r2, r0, 1
        nz.mov  pc, r0, sx_l
        in      r1, r0, SPI_DATA
        mov     pc, r6

        # sd_cmd (link r5): r4 the command byte (0x40 + n) * 256 + the CRC byte, r3 the argument; r1 := R1,
        # the first byte back with bit 7 clear within 8 (0xFF: none). First idle clocks until the card
        # gives 0xFF (it is ready, and it needs a byte of them after chip select falls and after a
        # response, or it loses its byte alignment). Keeps r3, r4; uses r1, r2, r6, r7.
sd_cmd: lmov    r7, 50000
sc_w:   mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        cmp     r1, r0, 0xFF
        z.mov   pc, r0, sc_c
        sub     r7, r0, 1
        nz.mov  pc, r0, sc_w
sc_c:   bperm   r1, r4, 0x4441         # the command byte
        jsr     r6, r0, sd_xfer
        bperm   r1, r3, 0x4443         # the argument, most significant byte first
        jsr     r6, r0, sd_xfer
        bperm   r1, r3, 0x4442
        jsr     r6, r0, sd_xfer
        bperm   r1, r3, 0x4441
        jsr     r6, r0, sd_xfer
        bperm   r1, r3, 0x4440
        jsr     r6, r0, sd_xfer
        bperm   r1, r4, 0x4440         # the CRC
        jsr     r6, r0, sd_xfer
        mov     r7, r0, 8
sc_r:   mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        mov     r2, r1
        and     r2, r0, 0x80
        z.mov   pc, r5                 # R1: bit 7 clear
        sub     r7, r0, 1
        nz.mov  pc, r0, sc_r
        mov     pc, r5

        # ---------------------------------------------------------------- SD INIT
sd_init:
        PUSH    (r8)
        PUSH    (r9)
        PUSH    (r10)
        lsto    r0, SD_STATE
        mov     r9, r0, 1              # the step, for a failure
        lmov    r1, SD_SLOW            # 80 clocks with chip select off
        out     r1, r0, SPI_CTL
        mov     r8, r0, 10
si_c:   mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        sub     r8, r0, 1
        nz.mov  pc, r0, si_c
        lmov    r1, SD_SLOW + 2        # chip select on
        out     r1, r0, SPI_CTL
        mov     r8, r0, 10             # CMD0 until 0x01 (idle): the first answer can be out of step
si_0:   mov     r3, r0
        mov     r4, r0, 0x4095
        jsr     r5, r0, sd_cmd
        cmp     r1, r0, 0x01
        z.mov   pc, r0, si_8
        sub     r8, r0, 1
        nz.mov  pc, r0, si_0
        mov     pc, r0, si_fail
si_8:   mov     r9, r0, 2              # CMD8: 2.7-3.6 V, the check pattern 0xAA
        mov     r3, r0, 0x1AA
        mov     r4, r0, 0x4887
        jsr     r5, r0, sd_cmd
        mov     r8, r0                 # ACMD41's argument: 0 for a version 1 card
        cmp     r1, r0, 0x05           # illegal command: a version 1 card (SDSC)
        z.mov   pc, r0, si_41
        cmp     r1, r0, 0x01
        nz.mov  pc, r0, si_fail
        mov     r7, r0, 4              # the R7's other 4 bytes, the last the pattern
si_r7:  mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        sub     r7, r0, 1
        nz.mov  pc, r0, si_r7
        cmp     r1, r0, 0xAA
        nz.mov  pc, r0, si_fail
        mov     r8, r0
        movt    r8, r0, 0x4000         # HCS: SDHC welcome
si_41:  mov     r9, r0, 3              # CMD55, ACMD41 until ready (0x00), about 2 s at most
        lmov    r10, 4000
si_a:   mov     r3, r0
        mov     r4, r0, 0x7701
        jsr     r5, r0, sd_cmd
        mov     r3, r8
        mov     r4, r0, 0x6901
        jsr     r5, r0, sd_cmd
        cmp     r1, r0
        z.mov   pc, r0, si_58
        cmp     r1, r0, 0x01           # busy: again; anything else is an error
        nz.mov  pc, r0, si_fail
        sub     r10, r0, 1
        nz.mov  pc, r0, si_a
        mov     pc, r0, si_fail
si_58:  mov     r10, r0, 1             # the state: ready, version 1, SDSC
        cmp     r8, r0
        z.mov   pc, r0, si_16
        mov     r9, r0, 4              # CMD58: the OCR's CCS (bit 30) says SDHC
        mov     r3, r0
        mov     r4, r0, 0x7A01
        jsr     r5, r0, sd_cmd
        cmp     r1, r0
        nz.mov  pc, r0, si_fail
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer        # the OCR's top byte: bit 6 CCS
        mov     r8, r1
        mov     r7, r0, 3
si_o:   mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        sub     r7, r0, 1
        nz.mov  pc, r0, si_o
        mov     r10, r0, 5             # version 2
        and     r8, r0, 0x40
        z.mov   pc, r0, si_16
        mov     r10, r0, 7             # and SDHC
        mov     pc, r0, si_ok
si_16:  mov     r9, r0, 5              # SDSC: CMD16, blocks of 512 bytes
        mov     r3, r0, 512
        mov     r4, r0, 0x5001
        jsr     r5, r0, sd_cmd
        cmp     r1, r0
        nz.mov  pc, r0, si_fail
si_ok:  lsto    r10, SD_STATE
        lmov    r1, SD_FAST            # chip select off, a byte of clocks after
        out     r1, r0, SPI_CTL
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        mov     r1, r10
        POP     (r10)
        POP     (r9)
        POP     (r8)
        SEC     ()
        mov     pc, r13
si_fail:
        and     r1, r0, 0xFF           # r2 := the step and the byte
        bperm   r2, r9, 0x4404
        or      r2, r1
        lmov    r1, SD_SLOW            # chip select off
        out     r1, r0, SPI_CTL
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        POP     (r10)
        POP     (r9)
        POP     (r8)
        mov     r1, r0
        CLC     ()
        mov     pc, r13

        # ---------------------------------------------------------------- SD READ BLOCK
sd_read_block:
        PUSH    (r8)
        PUSH    (r9)
        mov     r8, r2                 # where the words go
        mov     r3, r1                 # the argument: the block number (SDHC)
        lld     r2, SD_STATE
        cmp     r2, r0
        z.mov   pc, r0, rb_nc
        and     r2, r0, 2
        nz.mov  pc, r0, rb_a
        bperm   r3, r3, 0x2104         # SDSC: the byte address, block * 512
        add     r3, r3
rb_a:   lmov    r1, SD_FAST + 2        # chip select on
        out     r1, r0, SPI_CTL
        mov     r4, r0, 0x5101         # CMD17
        jsr     r5, r0, sd_cmd
        cmp     r1, r0
        z.mov   pc, r0, rb_t0
        and     r1, r0, 0xFF
        mov     r2, r0, 0x100          # refused: 0x100 + R1
        or      r2, r1
        mov     pc, r0, rb_fail
rb_t0:  lmov    r9, 0x40000            # the data token 0xFE (at most 100 ms; this is about 250)
rb_t:   mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        cmp     r1, r0, 0xFE
        z.mov   pc, r0, rb_d
        cmp     r1, r0, 0xFF
        z.mov   pc, r0, rb_n
        mov     r2, r0, 0x200          # an error token: 0x200 + it
        or      r2, r1
        mov     pc, r0, rb_fail
rb_n:   sub     r9, r0, 1
        nz.mov  pc, r0, rb_t
        mov     r2, r0, 0x300          # nothing in time
        mov     pc, r0, rb_fail
rb_d:   mov     r9, r0, 128            # 128 words of 4 bytes, byte 0 the lowest
rb_l:   mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        mov     r7, r1
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        bperm   r1, r1, 0x4404
        or      r7, r1
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        bperm   r1, r1, 0x4044
        or      r7, r1
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        bperm   r1, r1, 0x0444
        or      r7, r1
        sto     r7, r8
        add     r8, r0, 1
        sub     r9, r0, 1
        nz.mov  pc, r0, rb_l
        mov     r1, r0, 0xFF           # the CRC, 2 bytes, not checked
        jsr     r6, r0, sd_xfer
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        jsr     r5, r0, rb_off
        POP     (r9)
        POP     (r8)
        mov     r1, r0, 1
        SEC     ()
        mov     pc, r13
rb_nc:  mov     r2, r0                 # not started
rb_fail:
        jsr     r5, r0, rb_off
        POP     (r9)
        POP     (r8)
        mov     r1, r0
        CLC     ()
        mov     pc, r13
        # rb_off (link r5): chip select off and a byte of clocks after; keeps r2
rb_off: mov     r4, r2
        lmov    r1, SD_FAST
        out     r1, r0, SPI_CTL
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        mov     r2, r4
        mov     pc, r5

        # ---------------------------------------------------------------- SD STATUS
sd_status:
        lld     r1, SD_STATE
        mov     pc, r13

        # ---------------------------------------------------------------- SD WRITE BLOCK (04/12/2026)
sd_write_block:
        PUSH    (r8)
        PUSH    (r9)
        mov     r8, r2                 # where the words come from
        mov     r3, r1                 # the argument: the block number (SDHC)
        lld     r2, SD_STATE
        cmp     r2, r0
        z.mov   pc, r0, rb_nc
        and     r2, r0, 2
        nz.mov  pc, r0, wb_a
        bperm   r3, r3, 0x2104         # SDSC: the byte address, block * 512
        add     r3, r3
wb_a:   lmov    r1, SD_FAST + 2        # chip select on
        out     r1, r0, SPI_CTL
        mov     r4, r0, 0x5801         # CMD24
        jsr     r5, r0, sd_cmd
        cmp     r1, r0
        z.mov   pc, r0, wb_t
        and     r1, r0, 0xFF
        mov     r2, r0, 0x100          # refused: 0x100 + R1
        or      r2, r1
        mov     pc, r0, rb_fail
wb_t:   mov     r1, r0, 0xFF           # a byte's gap, then the data token
        jsr     r6, r0, sd_xfer
        mov     r1, r0, 0xFE
        jsr     r6, r0, sd_xfer
        mov     r9, r0, 128            # 128 words of 4 bytes, the lowest first
wb_l:   ld      r7, r8
        bperm   r1, r7, 0x4440
        jsr     r6, r0, sd_xfer
        bperm   r1, r7, 0x4441
        jsr     r6, r0, sd_xfer
        bperm   r1, r7, 0x4442
        jsr     r6, r0, sd_xfer
        bperm   r1, r7, 0x4443
        jsr     r6, r0, sd_xfer
        add     r8, r0, 1
        sub     r9, r0, 1
        nz.mov  pc, r0, wb_l
        mov     r1, r0, 0xFF           # the CRC, 2 bytes, not checked in SPI mode
        jsr     r6, r0, sd_xfer
        mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        mov     r9, r0, 8              # the data response, within 8 bytes
wb_r:   mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        cmp     r1, r0, 0xFF
        nz.mov  pc, r0, wb_d
        sub     r9, r0, 1
        nz.mov  pc, r0, wb_r
wb_d:   mov     r2, r1
        and     r2, r0, 0x1F
        cmp     r2, r0, 0x05
        z.mov   pc, r0, wb_b
        and     r1, r0, 0xFF
        mov     r2, r0, 0x200          # not accepted: 0x200 + the response
        or      r2, r1
        mov     pc, r0, rb_fail
wb_b:   lmov    r9, 0x80000            # busy (0x00) while the card writes it
wb_bl:  mov     r1, r0, 0xFF
        jsr     r6, r0, sd_xfer
        cmp     r1, r0
        nz.mov  pc, r0, wb_ok
        sub     r9, r0, 1
        nz.mov  pc, r0, wb_bl
        mov     r2, r0, 0x300          # still busy
        mov     pc, r0, rb_fail
wb_ok:  jsr     r5, r0, rb_off
        POP     (r9)
        POP     (r8)
        mov     r1, r0, 1
        SEC     ()
        mov     pc, r13
