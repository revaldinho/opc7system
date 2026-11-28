        # vidpat.s - a test pattern for the display (24/11/2026; needs VIDEO 1): a border on the frame's edges,
        # a grid (lines every 16, and every 32 pixels across), the diagonal x = 2y, a solid block, a one pixel
        # checkerboard block and an F drawn by bytes, white on black. Prints PATTERN and halts: the picture stays.
        ORG     0x1000
        mov     r2, r0, 0x0071
        out     r2, r0, 0x40
        mov     r1, r0                          # y
        mov     r4, r0, 0x1000                  # the word's I/O address
        lmov    r8, 0x00000
        movt    r8, r0, 0x8000                  # the diagonal's pixel: 0x80000000, and its word in r9
        mov     r9, r0
row:    mov     r2, r0                          # w: the word in the line
word:   lmov    r3, 0x00000
        movt    r3, r0, 0x8000                  # the vertical line (and left border) of each word
        cmp     r2, r0, 15
        z.or    r3, r0, 1                       # the right border
        mov     r5, r1
        and     r5, r0, 15
        z.mov   r3, r0, -1                      # a horizontal line
        cmp     r1, r0, 255
        z.mov   r3, r0, -1                      # the bottom border
        cmp     r2, r9
        z.or    r3, r8                          # the diagonal
        mov     r5, r1                          # the blocks: lines 160-223
        sub     r5, r0, 160
        cmp     r5, r0, 64
        c.mov   pc, r0, noblk                   # unsigned: 160 <= y < 224 only if y - 160 < 64
        cmp     r2, r0, 2
        z.mov   r3, r0, -1                      # solid: words 2 and 3
        cmp     r2, r0, 3
        z.mov   r3, r0, -1
        cmp     r2, r0, 12                      # checkerboard: words 12 and 13
        z.mov   pc, r0, chk
        cmp     r2, r0, 13
        nz.mov  pc, r0, noblk
chk:    lmov    r3, 0x0AAAA
        movt    r3, r0, 0xAAAA
        mov     r5, r1
        and     r5, r0, 1
        nz.mov  pc, r0, noblk
        lmov    r3, 0x05555
        movt    r3, r0, 0x5555
noblk:  out     r3, r4
        add     r4, r0, 1
        add     r2, r0, 1
        cmp     r2, r0, 16
        nz.mov  pc, r0, word
        lsr     r8, r8                          # the diagonal: two pixels right a line
        lsr     r8, r8
        cmp     r8, r0
        nz.mov  pc, r0, same
        movt    r8, r0, 0x8000
        add     r9, r0, 1
same:
        add     r1, r0, 1
        cmp     r1, r0, 256
        nz.mov  pc, r0, row
        # an F by bytes: lines 40-47, byte column 8 and again 16 lines down in column 10
        mov     r1, r0, 0x4A08                  # 0x4000 + 64 * 40 + 8
        jsr     r13, r0, drawf
        mov     r1, r0, 0x4E0A                  # line 56, column 10
        jsr     r13, r0, drawf
        mov     r6, r0, msg
pr:     ld      r1, r6
        z.mov   pc, r0, done
        ljsr    r13, SIO_WRITE_CHAR
        add     r6, r0, 1
        mov     pc, r0, pr
done:   halt    r0, r0
drawf:  mov     r2, r0, font
        mov     r3, r0, 8
df:     ld      r5, r2
        out     r5, r1
        add     r1, r0, 64
        add     r2, r0, 1
        sub     r3, r0, 1
        nz.mov  pc, r0, df
        mov     pc, r13
font:   WORD    0x7E, 0x40, 0x40, 0x7C, 0x40, 0x40, 0x40, 0x00
msg:    WORD    80, 65, 84, 84, 69, 82, 78, 10, 0
