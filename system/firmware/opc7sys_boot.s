        # opc7sys_boot.s - the boot from the SD card (04/12/2026; ../../doc/storage.md section 5), in the ROM's
        # gap at 0x0010-0x01FF. At reset the loader calls boot: after power-on or the button (not after a
        # break on the UART, RESET_ST, which is how sysload.py resets the system), it starts the card, finds
        # its FAT filesystem (FAT16 or FAT32; the first FAT partition, or from block 0), looks in the root
        # directory for CLI.BIN, checks its header and loads it: RAM zeroed from PROG_START below these
        # buffers (0x02000 up: as the loader's z), the words at the header's load address, their checksum checked;
        # then it runs it as the loader's g does (the stack at PROG_STACK, the caches invalidated), but with
        # CON_OUT the UART and the screen (if there is one), as the system's console. If any
        # of it fails boot returns, r3 the reason (a string for the loader to print), or 0 after a break.
        #
        # The program file (mkbin.py makes it from a program's .hex): 8 words, then the words from the
        # load address on, 4 bytes each, the lowest first:
        #   0 "OPC7" (0x3743504F)  1 load address  2 words  3 entry  4 checksum (the words + it = 0)
        #   5 version (1)  6, 7 0
        #
        # A small FAT reader, separate from software/fat.b: blocks through SD READ BLOCK into BUF, 128
        # words of 4 bytes, so the fields are whole words or parts of them. Registers: r8 the cluster
        # followed (0: FAT16's root directory, read as blocks), r9 the block in it (or in the root); links
        # r12 nextblk, r11 fatnext, r10 fatblk; boot's own on the stack.

        EQU     BUF, 0xFFD00           # a block (128 words), below the program stack's top
        EQU     FATBUF, 0xFFD80        # a block of the FAT
        EQU     BV, 0xFFC00            # the variables:
        EQU     B_FAT, BV + 0          #   the first FAT's block
        EQU     B_ROOT, BV + 1         #   FAT16's root directory: first block,
        EQU     B_ROOTN, BV + 2        #   and blocks
        EQU     B_DATA, BV + 3         #   cluster 2's block
        EQU     B_SPC, BV + 4          #   blocks a cluster
        EQU     B_F32, BV + 5          #   FAT32's root cluster (0: FAT16)
        EQU     B_FATBLK, BV + 6       #   the block in FATBUF (-1: none)
        EQU     B_LOAD, BV + 7         #   the header: load address, words, entry
        EQU     B_N, BV + 8
        EQU     B_ENTRY, BV + 9
        EQU     B_SUM, BV + 10         #   the checksum so far
        EQU     BUFL, BUF - 0x100000   # BUF as a 16-bit offset from r0: sign-extended, it wraps to the
        EQU     FATBUFL, FATBUF - 0x100000    # top 32K words of the 20-bit space (ld r1, r6, BUFL + k)

        ORG     0x0010
boot:   PUSH    (r13)
        mov     r3, r0                 # after a break: the loader, quietly
        in      r1, r0, RESET_ST
        and     r1, r0, 1
        nz.mov  pc, r0, bt_ret
        ljsr    r13, SD_INIT
        nc.mov  pc, r0, f_nocard
        mov     r1, r0                 # block 0: a boot sector, or a partition table
        mov     r8, r0                 # (r8: the volume's first block)
        jsr     r12, r0, rdbuf
        nc.mov  pc, r0, f_nofs
        jsr     r12, r0, isbpb
        c.mov   pc, r0, bt_bpb
        ld      r1, r0, BUFL + 127     # the table's signature 0xAA55, bytes 510-511
        bperm   r1, r1, 0x4432
        lmov    r2, 0xAA55
        cmp     r1, r2
        nz.mov  pc, r0, f_nofs
        mov     r6, r0                 # entries 0-3 (446 + 16e): the type is byte 2 of word 112 + 4e,
bt_pt:  ld      r1, r6, BUFL + 112     # the first block bytes 2-3 of word 113 and 0-1 of 114
        bperm   r1, r1, 0x4442
        cmp     r1, r0, 0x06           # FAT16 (0x04, 0x06, 0x0E), FAT32 (0x0B, 0x0C)
        z.mov   pc, r0, bt_pf
        cmp     r1, r0, 0x0B
        z.mov   pc, r0, bt_pf
        cmp     r1, r0, 0x0C
        z.mov   pc, r0, bt_pf
        cmp     r1, r0, 0x0E
        z.mov   pc, r0, bt_pf
        cmp     r1, r0, 0x04
        z.mov   pc, r0, bt_pf
        add     r6, r0, 4
        cmp     r6, r0, 16
        nz.mov  pc, r0, bt_pt
        mov     pc, r0, f_nofs
bt_pf:  ld      r1, r6, BUFL + 113
        bperm   r8, r1, 0x4432
        ld      r1, r6, BUFL + 114
        bperm   r1, r1, 0x1044
        or      r8, r1
        mov     r1, r8
        jsr     r12, r0, rdbuf
        nc.mov  pc, r0, f_nofs
        jsr     r12, r0, isbpb
        nc.mov  pc, r0, f_nofs

bt_bpb: ld      r1, r0, BUFL + 3       # bytes 12-15: 13 blocks a cluster, 14-15 reserved blocks
        bperm   r2, r1, 0x4441
        lsto    r2, B_SPC
        bperm   r1, r1, 0x4432
        add     r1, r8
        lsto    r1, B_FAT
        ld      r2, r0, BUFL + 5       # bytes 22-23: a FAT's blocks (FAT16; 0 for FAT32)
        bperm   r2, r2, 0x4432
        mov     r3, r0                 # FAT32's root cluster, or 0
        cmp     r2, r0
        nz.mov  pc, r0, bt_16
        ld      r2, r0, BUFL + 9       # FAT32: bytes 36-39 a FAT's blocks, 44-47 the root's cluster
        ld      r3, r0, BUFL + 11
bt_16:  lsto    r3, B_F32
        ld      r4, r0, BUFL + 4       # bytes 16-19: 16 the FATs (1 or 2), 17-18 root entries
        add     r1, r2                 # after the FATs: FAT16's root directory
        bperm   r5, r4, 0x4440
        cmp     r5, r0, 2
        z.add   r1, r2
        lsto    r1, B_ROOT
        bperm   r4, r4, 0x4421         # root entries, 16 a block
        lsr     r4, r4
        lsr     r4, r4
        lsr     r4, r4
        lsr     r4, r4
        lsto    r4, B_ROOTN
        add     r1, r4
        lsto    r1, B_DATA
        mov     r1, r0, -1
        lsto    r1, B_FATBLK

        lld     r8, B_F32              # the root directory: CLI.BIN, not a directory or the label
        mov     r9, r0
bt_dir: jsr     r12, r0, nextblk
        nc.mov  pc, r0, f_nocli
        mov     r6, r0                 # 16 entries, 8 words each
bt_de:  ld      r1, r6, BUFL
        mov     r2, r1
        and     r2, r0, 0xFF
        z.mov   pc, r0, f_nocli        # the directory's end
        mov     r2, r0, 0x4C43         # "CLI ": 0x20494C43
        movt    r2, r0, 0x2049
        cmp     r1, r2
        nz.mov  pc, r0, bt_dn
        ld      r1, r6, BUFL + 1       # "    "
        mov     r2, r0, 0x2020
        movt    r2, r0, 0x2020
        cmp     r1, r2
        nz.mov  pc, r0, bt_dn
        ld      r1, r6, BUFL + 2       # "BIN", then the attributes: not a directory or the label
        mov     r2, r0, 0x4942
        movt    r2, r0, 0x004E
        bperm   r1, r1, 0x4210
        cmp     r1, r2
        nz.mov  pc, r0, bt_dn
        ld      r1, r6, BUFL + 2
        bperm   r1, r1, 0x4443
        and     r1, r0, 0x18
        z.mov   pc, r0, bt_found
bt_dn:  add     r6, r0, 8
        cmp     r6, r0, 128
        nz.mov  pc, r0, bt_de
        mov     pc, r0, bt_dir

bt_found:                              # the first cluster: bytes 20-21 (high), 26-27 (low)
        ld      r1, r6, BUFL + 6
        bperm   r8, r1, 0x4432
        ld      r1, r6, BUFL + 5
        bperm   r1, r1, 0x1044
        or      r8, r1
        cmp     r8, r0
        z.mov   pc, r0, f_bad
        mov     r9, r0
        jsr     r12, r0, nextblk       # the header
        nc.mov  pc, r0, f_bad
        ld      r1, r0, BUFL           # "OPC7"
        mov     r2, r0, 0x504F
        movt    r2, r0, 0x3743
        cmp     r1, r2
        nz.mov  pc, r0, f_bad
        ld      r1, r0, BUFL + 5       # version 1
        cmp     r1, r0, 1
        nz.mov  pc, r0, f_bad
        ld      r4, r0, BUFL + 1       # load address: from PROG_START
        lsto    r4, B_LOAD
        cmp     r4, r0, PROG_START
        nc.mov  pc, r0, f_bad
        ld      r5, r0, BUFL + 2       # words: at least 1, and below BV
        lsto    r5, B_N
        cmp     r5, r0
        z.mov   pc, r0, f_bad
        add     r4, r5
        lmov    r2, BV                 # (lmov sign-extends: 0xFFFFFC00, so the top half set to 0x000F
        movt    r2, r0, 0x000F         # for comparing)
        cmp     r2, r4
        nc.mov  pc, r0, f_bad
        ld      r1, r0, BUFL + 3
        lsto    r1, B_ENTRY
        ld      r1, r0, BUFL + 4
        lsto    r1, B_SUM

        mov     r3, r0, s_boot         # "boot: CLI.BIN"
        jsr     r11, r0, puts
        mov     r1, r0, PROG_START     # RAM zeroed, PROG_START to below BV
        lmov    r2, BV
        movt    r2, r0, 0x000F
bt_z:   sto     r0, r1
        add     r1, r0, 1
        cmp     r1, r2
        nz.mov  pc, r0, bt_z

        lld     r10, B_LOAD            # the words: the first block's after the header, then whole blocks
        lld     r11, B_N
        mov     r6, r0, 8
bt_cp:  mov     r5, r0                 # the block's sum
bt_cw:  ld      r1, r6, BUFL
        sto     r1, r10
        add     r5, r1
        add     r10, r0, 1
        sub     r11, r0, 1
        z.mov   pc, r0, bt_cd
        add     r6, r0, 1
        cmp     r6, r0, 128
        nz.mov  pc, r0, bt_cw
        lld     r1, B_SUM
        add     r1, r5
        lsto    r1, B_SUM
        PUSH    (r10)                  # (fatnext and fatblk link through r11 and r10)
        PUSH    (r11)
        jsr     r12, r0, nextblk
        POP     (r11)
        POP     (r10)
        nc.mov  pc, r0, f_short
        mov     r6, r0
        mov     pc, r0, bt_cp
bt_cd:  lld     r1, B_SUM
        add     r1, r5
        cmp     r1, r0
        nz.mov  pc, r0, f_sum

        lld     r1, SCR_FLAG           # its output to the UART and, with a display, the screen: it is
        add     r1, r1                 # the console (CON_OUT: 1 the UART, 2 the screen; the loader's g
        add     r1, r0, 1              # leaves the UART alone)
        lsto    r1, CON_OUT
        mov     r1, r0, 3              # run it, as the loader's g
        out     r1, r0, CACHE_CTL
        lmov    r14, PROG_STACK
        lld     r1, B_ENTRY
        mov     pc, r1

f_nocard:                              # why not: the string for the loader
        mov     r3, r0, s_nocard
        mov     pc, r0, bt_ret
f_nofs: mov     r3, r0, s_nofs
        mov     pc, r0, bt_ret
f_nocli:
        mov     r3, r0, s_nocli
        mov     pc, r0, bt_ret
f_bad:  mov     r3, r0, s_bad
        mov     pc, r0, bt_ret
f_short:
        mov     r3, r0, s_short
        mov     pc, r0, bt_ret
f_sum:  mov     r3, r0, s_sum
bt_ret: POP     (r13)
        mov     pc, r13

        # rdbuf (link r12): block r1 into BUF; C set if read
rdbuf:  lmov    r2, BUF
        ljsr    r13, SD_READ_BLOCK
        mov     pc, r12

        # isbpb (link r12): C set if BUF holds a FAT boot sector: a jump (0xEB or 0xE9), 512 bytes a
        # block (bytes 11-12), 1 or 2 FATs (byte 16), the signature 0xAA55
isbpb:  ld      r1, r0, BUFL
        and     r1, r0, 0xFF
        cmp     r1, r0, 0xEB
        z.mov   pc, r0, ib_1
        cmp     r1, r0, 0xE9
        nz.mov  pc, r0, ib_no
ib_1:   ld      r1, r0, BUFL + 2       # byte 11 (0x00) the top of word 2,
        bperm   r1, r1, 0x4443
        cmp     r1, r0
        nz.mov  pc, r0, ib_no
        ld      r1, r0, BUFL + 3       # byte 12 (0x02) the bottom of word 3
        and     r1, r0, 0xFF
        cmp     r1, r0, 2
        nz.mov  pc, r0, ib_no
        ld      r1, r0, BUFL + 4
        and     r1, r0, 0xFF
        sub     r1, r0, 1
        cmp     r1, r0, 2              # 1 or 2 FATs: 0 or 1 here (unsigned)
        c.mov   pc, r0, ib_no
        ld      r1, r0, BUFL + 127
        bperm   r1, r1, 0x4432
        lmov    r2, 0xAA55
        cmp     r1, r2
        nz.mov  pc, r0, ib_no
        SEC     ()
        mov     pc, r12
ib_no:  CLC     ()
        mov     pc, r12

        # nextblk (link r12): the next block of the chain (r8, r9) into BUF; C clear at its end. Uses
        # r1-r7, r10, r11
nextblk:
        cmp     r8, r0
        nz.mov  pc, r0, nb_c
        lld     r1, B_ROOTN            # FAT16's root directory: B_ROOTN blocks from B_ROOT
        cmp     r9, r1
        c.mov   pc, r0, nb_end
        lld     r1, B_ROOT
        add     r1, r9
        add     r9, r0, 1
        mov     pc, r0, rdbuf
nb_c:   lld     r1, B_SPC
        cmp     r9, r1
        nc.mov  pc, r0, nb_b
        jsr     r11, r0, fatnext       # the cluster done: the next
        mov     r9, r0
        cmp     r8, r0
        z.mov   pc, r0, nb_end
nb_b:   mov     r1, r8                 # B_DATA + (cluster - 2) * B_SPC + r9
        sub     r1, r0, 2
        lld     r2, B_SPC
nb_m:   lsr     r2, r2
        z.mov   pc, r0, nb_a
        add     r1, r1
        mov     pc, r0, nb_m
nb_a:   lld     r2, B_DATA
        add     r1, r2
        add     r1, r9
        add     r9, r0, 1
        mov     pc, r0, rdbuf
nb_end: CLC     ()
        mov     pc, r12

        # fatnext (link r11): r8 := the cluster after r8, or 0 at the chain's end (or a link not to a
        # cluster). Uses r1-r7, r10
fatnext:
        lld     r1, B_F32
        cmp     r1, r0
        nz.mov  pc, r0, fn_32
        bperm   r3, r8, 0x4321         # FAT16: block r8 >> 8, word (r8 & 255) >> 1, its half r8 & 1
        jsr     r10, r0, fatblk
        mov     r4, r8
        and     r4, r0, 0xFF
        lsr     r4, r4
        ld      r2, r4, FATBUFL
        bperm   r1, r2, 0x4410
        and     r8, r0, 1
        nz.bperm r1, r2, 0x4432
        lmov    r2, 0xFFF8
        mov     pc, r0, fn_chk
fn_32:  mov     r3, r8                 # FAT32: block r8 >> 7, word r8 & 127, 28 bits
        add     r3, r3
        bperm   r3, r3, 0x4321
        jsr     r10, r0, fatblk
        mov     r4, r8
        and     r4, r0, 127
        ld      r1, r4, FATBUFL
        mov     r2, r0, -1
        movt    r2, r0, 0x0FFF
        and     r1, r2
        mov     r2, r0, -8             # 0xFFFFFFF8, then 0x0FFFFFF8
        movt    r2, r0, 0x0FFF
fn_chk: mov     r8, r1
        cmp     r1, r2                 # the end: from r2 up, or below 2
        c.mov   r8, r0
        cmp     r1, r0, 2
        nc.mov  r8, r0
        mov     pc, r11

        # fatblk (link r10): FAT block r3 into FATBUF (if not there already). Uses r1-r7
fatblk: lld     r1, B_FAT
        add     r1, r3
        lld     r2, B_FATBLK
        cmp     r1, r2
        z.mov   pc, r10
        lsto    r1, B_FATBLK
        lmov    r2, FATBUF
        PUSH    (r13)
        ljsr    r13, SD_READ_BLOCK
        POP     (r13)
        mov     pc, r10

s_nocard:
        STRING  "boot: no SD card\r\n"
        WORD    0
s_nofs: STRING  "boot: no FAT filesystem\r\n"
        WORD    0
s_nocli:
        STRING  "boot: no CLI.BIN\r\n"
        WORD    0
s_bad:  STRING  "boot: CLI.BIN is not a program\r\n"
        WORD    0
s_boot: STRING  "boot: CLI.BIN\r\n"
        WORD    0
s_short:
        STRING  "boot: CLI.BIN is too short\r\n"
        WORD    0
s_sum:  STRING  "boot: CLI.BIN's checksum is wrong\r\n"
        WORD    0
