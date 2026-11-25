        # opc7sys_screen.s - text on the display, and I/O for BCPL, in the OPC7 system's boot ROM (24/11/2026),
        # assembled into it after the loader and opc7sys_rom.s, with opc7sys_font.s (mkfont.py). Needs VIDEO 1 for the
        # screen; without it the routines do nothing visible (the I/O isn't decoded: the cursor reads 0).
        #
        # Programs call the entries below by address, as BCPL's sys(Sys_ext, entry, p1, p2, p3): p1 in r1,
        # r2 pointing to the others, link r13, the result in r1. They use r1-r7 only, and the stack (r14).
        # The table's addresses stay as they are; new entries go at its end.
        #   0x0400 wrch(ch)          text output: 8 backspace, 9 tab, 10 new line, 12 clear, 13 return; other
        #                            codes below 32 nothing; the rest drawn, wrapping and scrolling
        #   0x0401 clear()           clear the screen, the cursor to the top left
        #   0x0402 draw(ch, col, row)  draw any character (0-255), the cursor left alone
        #   0x0403 scroll()          up a text line, the bottom one cleared
        #   0x0404 inw(port)         0x0405 outw(port, value)
        #   0x0406 outblk(port, vec, n)   vec's n words to n ports from port on
        #   0x0407 inblk(port, vec, n)    the same, ports to memory
        #   0x0408 fill(port, value, n)   value to n ports
        # The text screen is 64 x 32. The cursor is in the display's register 0x41, col + 256 * row; a col of
        # 64 is a line just filled, whose new line comes with the next character (so a full line and then
        # a new line are one new line).
        EQU     VID_CUR, 0x41
        EQU     FONT, 0x0600

        ORG     0x0400
        lmov    pc, scr_wrch
        lmov    pc, scr_clear
        lmov    pc, scr_draw
        lmov    pc, scr_scroll
        lmov    pc, io_inw
        lmov    pc, io_outw
        lmov    pc, io_outblk
        lmov    pc, io_inblk
        lmov    pc, io_fill

        ORG     0x0420
scr_wrch:
        and     r1, r0, 0xFF
        in      r4, r0, VID_CUR
        cmp     r1, r0, 32
        nc.mov  pc, r0, sw_ctl
        mov     r5, r4
        and     r5, r0, 0x40                    # the line is full: its new line first
        z.mov   pc, r0, sw_draw
        PUSH    (r13)
        PUSH    (r1)
        jsr     r13, r0, newline
        POP     (r1)
        POP     (r13)
sw_draw:
        PUSH    (r13)
        jsr     r13, r0, glyph                  # (keeps r4)
        POP     (r13)
        add     r4, r0, 1
        out     r4, r0, VID_CUR
        mov     pc, r13
sw_ctl:
        cmp     r1, r0, 10
        z.mov   pc, r0, newline
        cmp     r1, r0, 13
        z.mov   pc, r0, sw_cr
        cmp     r1, r0, 12
        z.mov   pc, r0, scr_clear
        cmp     r1, r0, 9
        z.mov   pc, r0, sw_tab
        cmp     r1, r0, 8
        nz.mov  pc, r13
        mov     r5, r4                          # backspace: not past the start of the line
        and     r5, r0, 0x7F
        z.mov   pc, r13
        sub     r4, r0, 1
        out     r4, r0, VID_CUR
        mov     pc, r13
sw_cr:  and     r4, r0, 0x1F00
        out     r4, r0, VID_CUR
        mov     pc, r13
sw_tab: mov     r5, r4
        and     r5, r0, 0x40
        nz.mov  pc, r13
        or      r4, r0, 7                       # to the next multiple of 8 (64: the line is full)
        add     r4, r0, 1
        out     r4, r0, VID_CUR
        mov     pc, r13

        # newline (link r13): the start of the next line, scrolling at the bottom; r4 := the cursor
newline:
        and     r4, r0, 0x1F00
        add     r4, r0, 0x0100
        cmp     r4, r0, 0x2000
        z.mov   pc, r0, nl_scroll
        out     r4, r0, VID_CUR
        mov     pc, r13
nl_scroll:
        PUSH    (r13)
        jsr     r13, r0, scr_scroll
        POP     (r13)
        lmov    r4, 0x1F00
        out     r4, r0, VID_CUR
        mov     pc, r13

        # glyph (link r13): draw character r1 at cursor r4 (col + 256 * row); uses r1-r3, r5, r6. Each row
        # is a byte: 0x4000 + 64 * (8 * row + k) + col
glyph:
        mov     r3, r4
        and     r3, r0, 0x1F00
        add     r3, r3
        mov     r2, r4
        and     r2, r0, 0x3F
        add     r3, r2
        add     r1, r1
        ld      r5, r1, FONT
        ld      r6, r1, FONT + 1
        bperm   r1, r5, 0x4443
        out     r1, r3, 0x4000
        bperm   r1, r5, 0x4442
        out     r1, r3, 0x4040
        bperm   r1, r5, 0x4441
        out     r1, r3, 0x4080
        out     r5, r3, 0x40C0
        bperm   r1, r6, 0x4443
        out     r1, r3, 0x4100
        bperm   r1, r6, 0x4442
        out     r1, r3, 0x4140
        bperm   r1, r6, 0x4441
        out     r1, r3, 0x4180
        out     r6, r3, 0x41C0
        mov     pc, r13

scr_draw:
        ld      r4, r2, 1                       # row
        bperm   r4, r4, 0x4404
        ld      r3, r2                          # col
        and     r3, r0, 0x3F
        add     r4, r3
        and     r4, r0, 0x1F3F
        and     r1, r0, 0xFF
        mov     pc, r0, glyph                   # (returns to r13)

scr_clear:
        out     r0, r0, VID_CUR
        mov     r1, r0, 0x1000
        mov     r3, r0
        mov     r4, r0, 4096
        mov     pc, r0, fill_go

        # 31 text lines are 3968 words, four at a time
scr_scroll:
        mov     r1, r0
ss_l:   in      r2, r1, 0x1080
        in      r3, r1, 0x1081
        in      r4, r1, 0x1082
        in      r5, r1, 0x1083
        out     r2, r1, 0x1000
        out     r3, r1, 0x1001
        out     r4, r1, 0x1002
        out     r5, r1, 0x1003
        add     r1, r0, 4
        cmp     r1, r0, 3968
        nz.mov  pc, r0, ss_l
        mov     r1, r0, 0x1F80
        mov     r3, r0
        mov     r4, r0, 128
        mov     pc, r0, fill_go

io_inw: in      r1, r1
        mov     pc, r13
io_outw:
        ld      r3, r2
        out     r3, r1
        mov     pc, r13
io_outblk:
        ld      r3, r2                          # vec
        ld      r4, r2, 1                       # n
        cmp     r4, r0
        z.mov   pc, r13
ob_l:   ld      r5, r3
        add     r3, r0, 1
        out     r5, r1
        add     r1, r0, 1
        sub     r4, r0, 1
        nz.mov  pc, r0, ob_l
        mov     pc, r13
io_inblk:
        ld      r3, r2
        ld      r4, r2, 1
        cmp     r4, r0
        z.mov   pc, r13
ib_l:   in      r5, r1
        add     r1, r0, 1
        sto     r5, r3
        add     r3, r0, 1
        sub     r4, r0, 1
        nz.mov  pc, r0, ib_l
        mov     pc, r13
io_fill:
        ld      r3, r2                          # value
        ld      r4, r2, 1                       # n
        cmp     r4, r0
        z.mov   pc, r13
fill_go:
        out     r3, r1
        add     r1, r0, 1
        sub     r4, r0, 1
        nz.mov  pc, r0, fill_go
        mov     pc, r13
