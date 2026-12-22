        # opc7sys_screen.s - the jump block's TXT, GRA, SCR and IO calls (text and graphics on the display,
        # I/O for BCPL) in the OPC7 system's boot ROM (24/11/2026; the jump block's 28/11/2026), assembled
        # after opc7sys_rom.s, which it follows in the ROM, with the font (opc7sys_font.s, mkfont.py: in RAM
        # at FONT, opc7sys_defs.s, from the table ROM). Without a display (VIDEO 0) the I/O isn't decoded: the calls do nothing visible and read 0.
        # Each call: link r13, arguments in r1-r5, may change r1-r7 and the flags (see opc7sys_rom.s).
        #
        # The text screen is 64 x 32. The cursor is in the display's register 0x41, col + 256 * row; a col of
        # 64 is a line just filled, whose new line comes with the next character (so a full line and then
        # a new line are one new line). The frame is 512 x 256 pixels, by bytes at 0x4000 + 64 * y + x / 8
        # (bit 7 the leftmost), or by words at 0x1000 + 16 * y + x / 32.

        # ---------------------------------------------------------------- TXT: text
        # TXT OUTPUT (09/12/2026): TXT OUTPUT RAW, through its slot (so redirecting that redirects both),
        # keeping every register but the flags, as the CPC's TXT OUTPUT does: for assembler, and CON WRCH
txt_output:
        mov     r14, r14, -8
        sto     r7, r14, 8
        sto     r1, r14, 1
        sto     r2, r14, 2
        sto     r3, r14, 3
        sto     r4, r14, 4
        sto     r5, r14, 5
        sto     r6, r14, 6
        sto     r13, r14, 7
        ljsr    r13, TXT_OUTPUT_RAW
        ld      r1, r14, 1
        ld      r2, r14, 2
        ld      r3, r14, 3
        ld      r4, r14, 4
        ld      r5, r14, 5
        ld      r6, r14, 6
        ld      r13, r14, 7
        ld      r7, r14, 8
        mov     r14, r14, 8
        mov     pc, r13
        # TXT OUTPUT RAW: r1 a character: 8 backspace, 9 tab, 10 new line, 12 clear, 13 return; other
        # codes below 32 nothing; the rest drawn, wrapping and scrolling. Uses r1-r7 (BCPL's SCREEN: calls
        # this one, keeping nothing itself; TXT OUTPUT until 09/12/2026)
txt_output_raw:
        lld     r7, SCR_COL                     # the colour display: opc7sys_colour.s's
        nz.mov  pc, r0, c_output_raw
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
        z.mov   pc, r0, txt_clear
        cmp     r1, r0, 9
        z.mov   pc, r0, sw_tab
        cmp     r1, r0, 8
        nz.mov  pc, r13
        mov     r5, r4                          # backspace: back a column; from the first, to the last of
        and     r5, r0, 0x7F                    # the row above (as the BBC's VDU 8: a wrapped line can be
        z.mov   pc, r0, sw_bsup                 # edited); not past the top left
        sub     r4, r0, 1
        out     r4, r0, VID_CUR
        mov     pc, r13
sw_bsup:
        cmp     r4, r0, 0x0100
        nc.mov  pc, r13
        sub     r4, r0, 0x0100 - 63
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
        jsr     r13, r0, txt_scroll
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
        lld     r2, TXT_INV                     # inverse: all ones
        xor     r5, r2
        xor     r6, r2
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

txt_draw_char:                                  # r1 any character (0-255), r2 col, r3 row: the cursor left alone
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_draw_char
        bperm   r4, r3, 0x4404                  # row * 256
        and     r2, r0, 0x3F
        add     r4, r2
        and     r4, r0, 0x1F3F
        and     r1, r0, 0xFF
        mov     pc, r0, glyph                   # (returns to r13)

txt_clear:                                      # the screen cleared, the cursor to the top left
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_clear
        out     r0, r0, VID_CUR
        mov     r1, r0, 0x1000
        lld     r3, TXT_INV                     # (to the background)
        mov     r4, r0, 4096
        mov     pc, r0, fill_go

        # TXT SCROLL: up a text line, the bottom one cleared. 31 text lines are 3968 words, four at a time
txt_scroll:
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_scroll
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
        lld     r3, TXT_INV
        mov     r4, r0, 128
        mov     pc, r0, fill_go

txt_set_cursor:                                 # r1 col (0-63), r2 row (0-31)
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_set_cursor
        bperm   r2, r2, 0x4404
        and     r2, r0, 0x1F00
        and     r1, r0, 0x3F
        or      r1, r2
        out     r1, r0, VID_CUR
        mov     pc, r13
txt_get_cursor:                                 # r1 col (64: the line just filled), r2 row
        in      r2, r0, VID_CUR
        mov     r1, r2
        and     r1, r0, 0x7F
        bperm   r2, r2, 0x4441
        mov     pc, r13
txt_cur_on:                                     # the cursor shown (blinking)
        in      r1, r0, VID_CTL
        or      r1, r0, 2
        out     r1, r0, VID_CTL
        mov     pc, r13
txt_cur_off:
        in      r1, r0, VID_CTL
        and     r1, r0, 0x7FFD
        out     r1, r0, VID_CTL
        mov     pc, r13

        # TXT SET COLOURS: r1 foreground, r2 background, r3 border, each 0-7 (4 red, 2 green, 1 blue)
txt_set_colours:
        in      r4, r0, VID_CTL
        and     r4, r0, 3                       # the display and cursor bits kept
        and     r1, r0, 7
        add     r1, r1
        add     r1, r1
        add     r1, r1
        add     r1, r1
        or      r4, r1
        and     r2, r0, 7
        bperm   r2, r2, 0x4404
        or      r4, r2
        and     r3, r0, 7
        bperm   r3, r3, 0x4404
        add     r3, r3
        add     r3, r3
        add     r3, r3
        add     r3, r3
        or      r4, r3
        out     r4, r0, VID_CTL
        mov     pc, r13
txt_get_colours:                                # r1 foreground, r2 background, r3 border
        in      r4, r0, VID_CTL
        lsr     r1, r4
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        and     r1, r0, 7
        bperm   r2, r4, 0x4441
        lsr     r3, r2
        lsr     r3, r3
        lsr     r3, r3
        lsr     r3, r3
        and     r2, r0, 7
        and     r3, r0, 7
        mov     pc, r13

        # TXT SET INVERSE (16/12/2026): r1 0: characters drawn as they are, the screen cleared and scrolled
        # to clear pixels; not 0: inverse, all of it to set ones. What is on the screen stays. Uses r1.
txt_set_inverse:
        cmp     r1, r0
        nz.mov  r1, r0, -1
        lsto    r1, TXT_INV
        mov     pc, r13

        # TXT SET MATRIX (14/12/2026): r1 a character (0-255), r2 its rows 0-3, r3 rows 4-7 (the font's
        # form: the first row in the top byte, the leftmost pixel in a byte's top bit); C set. Not a
        # character: C clear. The font is in the tables' RAM, write protected (MEM_PROT): WP is cleared for
        # the two stores and put back as it was, with interrupts off meanwhile, so that nothing else can
        # store there unprotected. Characters on the screen are not redrawn. Uses r4.
txt_set_matrix:
        cmp     r1, r0, 256
        c.mov   pc, r0, mx_no
        PUSH    (r5)
        getpsr  r5, psr
        putpsr  psr, r0                         # interrupts off
        in      r4, r0, MEM_PROT
        and     r4, r0, 1                       # WP as it was (a program may have cleared it)
        out     r0, r0, MEM_PROT                # off (bit 1 0: the dropped flag left alone)
        add     r1, r1
        sto     r2, r1, FONT
        sto     r3, r1, FONT + 1
        out     r4, r0, MEM_PROT                # (counts from the next store: these two are done)
        putpsr  psr, r5
        POP     (r5)
        SEC     ()
        mov     pc, r13
mx_no:  mov     r1, r0
        CLC     ()
        mov     pc, r13
        # TXT GET MATRIX (14/12/2026): r1 a character (0-255); r1 := its rows 0-3, r2 rows 4-7, C set. Not
        # a character: r1 0, C clear.
txt_get_matrix:
        cmp     r1, r0, 256
        c.mov   pc, r0, mx_no
        add     r1, r1
        ld      r2, r1, FONT + 1
        ld      r1, r1, FONT
        SEC     ()
        mov     pc, r13

        # TXT SET PEN, SET PAPER (21/12/2026): r1 the ink of text, and of its background (0-15; the colour display's,
        # cleared and scrolled to the paper). The Tang Nano's display hasn't them: TXT SET INVERSE is its way.
txt_set_pen:
        and     r1, r0, 15
        lsto    r1, TXT_PEN
        mov     pc, r13
txt_set_paper:
        and     r1, r0, 15
        lsto    r1, TXT_PAPER
        mov     pc, r13
txt_get_pen:                                    # r1 the pen, r2 the paper
        lld     r1, TXT_PEN
        lld     r2, TXT_PAPER
        mov     pc, r13

        # ---------------------------------------------------------------- GRA: graphics
        # GRA PLOT: r1 x (0-511), r2 y (0-255), r3 the mode: 0 clear, 2 invert, 4 the pen (GRA SET PEN), 5
        # nothing, else set (so BCPL's TRUE sets); a point off the frame is left out. Uses r1-r5, r7.
gra_plot:
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_plot
        mov     r5, r13
        # plot_core (link r5): the same, using r1-r4
plot_core:
        cmp     r3, r0, 4                       # the pen: what it does here
        z.lld   r3, GRA_OP
        cmp     r3, r0, 5
        z.mov   pc, r5
        cmp     r1, r0, 512                     # unsigned: negative ones too
        c.mov   pc, r5
        cmp     r2, r0, 256
        c.mov   pc, r5
        bperm   r4, r2, 0x4404                  # the byte: r4 := 64 * y + x / 8
        lsr     r4, r4
        lsr     r4, r4
        mov     r2, r1
        and     r2, r0, 7
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        add     r4, r1
        mov     r1, r0, 0x80                    # its bit: 0x80 >> (x mod 8)
pl_s:   sub     r2, r0, 1
        mi.mov  pc, r0, pl_g
        lsr     r1, r1
        mov     pc, r0, pl_s
pl_g:   in      r2, r4, 0x4000
        cmp     r3, r0
        z.mov   pc, r0, pl_clr
        cmp     r3, r0, 2
        z.mov   pc, r0, pl_inv
        or      r2, r1
        out     r2, r4, 0x4000
        mov     pc, r5
pl_inv: xor     r2, r1
        out     r2, r4, 0x4000
        mov     pc, r5
pl_clr: not     r1, r1
        and     r2, r1
        out     r2, r4, 0x4000
        mov     pc, r5

gra_test:                                       # r1 x, r2 y: r1 := 1 if the pixel is set, else 0 (0 off the frame)
        lld     r7, SCR_COL                     # (the colour display: its ink)
        nz.mov  pc, r0, c_test
        cmp     r1, r0, 512
        c.mov   pc, r0, gt_no
        cmp     r2, r0, 256
        c.mov   pc, r0, gt_no
        bperm   r4, r2, 0x4404                  # the byte: r4 := 64 * y + x / 8
        lsr     r4, r4
        lsr     r4, r4
        mov     r2, r1
        and     r2, r0, 7
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        add     r4, r1
        mov     r1, r0, 0x80                    # its bit: 0x80 >> (x mod 8)
gt_s:   sub     r2, r0, 1
        mi.mov  pc, r0, gt_g
        lsr     r1, r1
        mov     pc, r0, gt_s
gt_g:   in      r2, r4, 0x4000
        and     r2, r1
        nz.mov  r2, r0, 1
        mov     r1, r2
        mov     pc, r13
gt_no:  mov     r1, r0
        mov     pc, r13

        # GRA LINE: r1 x0, r2 y0, r3 x1, r4 y1, r5 as GRA PLOT's r3: every point from x0, y0 to x1, y1
        # (Bresenham's; the points off the frame left out). r8-r12 used, on the stack.
gra_line:
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_line
        lmov    r6, plot_core
        # line_core (link r13): the same, but each point given to the routine at r6 (link r5, r1 x, r2 y,
        # r3 the r5 given here; it may change r1-r4): plot_core, or tri_rec for a triangle's edges
line_core:
        PUSH    (r8)
        PUSH    (r9)
        PUSH    (r10)
        PUSH    (r11)
        PUSH    (r12)
        PUSH    (r13)
        PUSH    (r6)                            # the point routine, at r14 + 2
        PUSH    (r5)                            # the mode, at r14 + 1
        mov     r6, r1                          # x
        mov     r7, r2                          # y
        mov     r10, r0, 1                      # sx
        mov     r8, r3
        sub     r8, r1                          # dx = |x1 - x0|
        pl.mov  pc, r0, gl_a
        not     r8, r8, -1
        mov     r10, r0, -1
gl_a:   mov     r11, r0, 1                      # sy
        mov     r9, r4
        sub     r9, r2                          # dy = |y1 - y0|
        pl.mov  pc, r0, gl_b
        not     r9, r9, -1
        mov     r11, r0, -1
gl_b:   mov     r13, r8                         # n = max(dx, dy): the points after the first
        cmp     r8, r9
        mi.mov  r13, r9
        mov     r12, r8
        sub     r12, r9                         # err = dx - dy
gl_l:   mov     r1, r6
        mov     r2, r7
        ld      r3, r14, 1
        ld      r4, r14, 2
        jsr     r5, r4
        sub     r13, r0, 1
        mi.mov  pc, r0, gl_done
        mov     r4, r12
        add     r4, r12                         # e2 = 2 * err
        mov     r1, r4
        add     r1, r9                          # e2 > -dy: a step in x
        z.mov   pc, r0, gl_c
        mi.mov  pc, r0, gl_c
        sub     r12, r9
        add     r6, r10
gl_c:   mov     r1, r4
        sub     r1, r8                          # e2 < dx: a step in y
        pl.mov  pc, r0, gl_l
        add     r12, r8
        add     r7, r11
        mov     pc, r0, gl_l
gl_done:
        POP     (r5)
        POP     (r6)
        POP     (r13)
        POP     (r12)
        POP     (r11)
        POP     (r10)
        POP     (r9)
        POP     (r8)
        mov     pc, r13

        # span (link r13): row r2's points from x r1 to x r3 (r1 <= r3; the frame's part of them), in mode
        # r4. Uses r1-r7.
span:
        cmp     r2, r0, 256                     # a row off the frame (negative ones too)
        c.mov   pc, r13
        mov     r6, r1
        cmp     r6, r0                          # x from max(r1, 0)
        mi.mov  r6, r0
        mov     r7, r3
        cmp     r7, r0, 511                     # to min(r3, 511)
        pl.mov  r7, r0, 511
        mov     r1, r7
        sub     r1, r6
        mi.mov  pc, r13                         # nothing left
        PUSH    (r13)
        PUSH    (r2)
        PUSH    (r4)
sp_l:   mov     r1, r6
        ld      r2, r14, 2
        ld      r3, r14, 1
        jsr     r5, r0, plot_core
        add     r6, r0, 1
        cmp     r7, r6
        pl.mov  pc, r0, sp_l
        POP     (r4)
        POP     (r2)
        POP     (r13)
        mov     pc, r13

        # GRA FILL RECT: r1 x, r2 y, r3 w, r4 h, r5 the mode (as GRA PLOT's r3): the w x h points from x, y
        # (the frame's part of them; none if w or h is 0 or less). r8-r10 used, on the stack.
gra_fill_rect:
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_fill_rect
        cmp     r3, r0, 1
        mi.mov  pc, r13
        cmp     r4, r0, 1
        mi.mov  pc, r13
        PUSH    (r8)
        PUSH    (r9)
        PUSH    (r10)
        PUSH    (r13)
        mov     r8, r2                          # y
        mov     r9, r2
        add     r9, r4                          # y + h
        mov     r10, r1
        add     r10, r3
        sub     r10, r0, 1                      # x + w - 1
        PUSH    (r1)                            # x, at r14 + 2
        PUSH    (r5)                            # the mode, at r14 + 1
fr_l:   ld      r1, r14, 2
        mov     r2, r8
        mov     r3, r10
        ld      r4, r14, 1
        jsr     r13, r0, span
        add     r8, r0, 1
        cmp     r8, r9
        mi.mov  pc, r0, fr_l
        POP     (r5)
        POP     (r1)
        POP     (r13)
        POP     (r10)
        POP     (r9)
        POP     (r8)
        mov     pc, r13

        # GRA FILL TRIANGLE: r1 the address of 6 words, x0, y0, x1, y1, x2, y2; r2 the mode (as GRA PLOT's
        # r3): the triangle's points, edges included (the frame's part of them). Its edges are walked as
        # GRA LINE's are, each point giving its row's least and greatest x in a table on the stack (2
        # words a row, 512 in all), then each row's span is plotted. r8-r12 used, on the stack.
gra_fill_triangle:
        lld     r7, SCR_COL
        nz.mov  pc, r0, c_fill_triangle
        PUSH    (r8)
        PUSH    (r9)
        PUSH    (r13)
        PUSH    (r2)                            # the mode
        mov     r8, r1                          # the points
        mov     r14, r14, -512                  # the table: row y at r14 + 1 + 2y
        mov     r9, r14, 1
        mov     r1, r0, 256
        mov     r2, r0, -1
        lsr     r3, r2                          # 0x7FFFFFFF: no least x yet
        not     r4, r3                          # 0x80000000: no greatest
ft_i:   sto     r3, r9
        sto     r4, r9, 1
        add     r9, r0, 2
        sub     r1, r0, 1
        nz.mov  pc, r0, ft_i
        lmov    r6, tri_rec
        mov     r5, r14, 1                      # (as the point routine's r3)
        ld      r1, r8
        ld      r2, r8, 1
        ld      r3, r8, 2
        ld      r4, r8, 3
        jsr     r13, r0, line_core              # x0, y0 to x1, y1
        mov     r5, r14, 1
        ld      r1, r8, 2
        ld      r2, r8, 3
        ld      r3, r8, 4
        ld      r4, r8, 5
        jsr     r13, r0, line_core              # x1, y1 to x2, y2
        mov     r5, r14, 1
        ld      r1, r8, 4
        ld      r2, r8, 5
        ld      r3, r8
        ld      r4, r8, 1
        jsr     r13, r0, line_core              # x2, y2 to x0, y0
        mov     r8, r0                          # each row's span
        mov     r9, r14, 1
ft_r:   ld      r1, r9
        ld      r3, r9, 1
        scmp    r3, r1
        mi.mov  pc, r0, ft_n                    # none in this row
        mov     r2, r8
        ld      r4, r14, 513                    # the mode
        jsr     r13, r0, span
ft_n:   add     r9, r0, 2
        add     r8, r0, 1
        cmp     r8, r0, 256
        nz.mov  pc, r0, ft_r
        mov     r14, r14, 512
        POP     (r2)
        POP     (r13)
        POP     (r9)
        POP     (r8)
        mov     pc, r13

        # tri_rec (link r5): the point r1 x, r2 y into the table at r3 (its row's least and greatest x)
tri_rec:
        cmp     r2, r0, 256                     # rows off the frame aren't kept
        c.mov   pc, r5
        add     r3, r2
        add     r3, r2
        ld      r4, r3
        scmp    r1, r4
        mi.sto  r1, r3
        ld      r4, r3, 1
        scmp    r4, r1
        mi.sto  r1, r3, 1
        mov     pc, r5

        # GRA SET PEN: r1 colour, r2 action (BBC BASIC's GCOL: 0 store, 1 OR, 2 AND, 3 EOR, 4 invert, else
        # leave the pixel). With one bit a pixel the colour's bit 0 is the pixel's (as in the BBC Micro's
        # two-colour modes), so the pen sets, clears, inverts or leaves a pixel: GRA_OP, for mode 4.
gra_set_pen:
        lsto    r1, GRA_COL
        lsto    r2, GRA_ACT
        and     r1, r0, 1                       # the bit
        mov     r3, r0, 5                       # nothing, unless
        cmp     r2, r0
        z.mov   r3, r1                          # store: the bit (0 clear, 1 set)
        cmp     r2, r0, 1
        z.cmp   r1, r0, 1
        z.mov   r3, r0, 1                       # OR 1: set
        cmp     r2, r0, 2
        z.cmp   r1, r0
        z.mov   r3, r0                          # AND 0: clear
        cmp     r2, r0, 3
        z.cmp   r1, r0, 1
        z.mov   r3, r0, 2                       # EOR 1: invert
        cmp     r2, r0, 4
        z.mov   r3, r0, 2                       # invert
        lsto    r3, GRA_OP
        mov     pc, r13

gra_get_pen:                                    # r1 colour, r2 action
        lld     r1, GRA_COL
        lld     r2, GRA_ACT
        mov     pc, r13

        # ---------------------------------------------------------------- SCR: the display
scr_present:                                    # r1 1 if there is a display, else 0; C the same
        lld     r1, SCR_FLAG
        cmp     r1, r0, 1                       # C set if r1 >= 1
        mov     pc, r13
scr_on:
        in      r1, r0, VID_CTL
        or      r1, r0, 1
        out     r1, r0, VID_CTL
        mov     pc, r13
scr_off:
        in      r1, r0, VID_CTL
        and     r1, r0, 0x7FFE
        out     r1, r0, VID_CTL
        mov     pc, r13
scr_wait_flyback:                               # until the vertical blanking starts (at once without a display)
        lld     r1, SCR_FLAG
        z.mov   pc, r13
sf_in:  in      r1, r0, VID_CTL                 # bit 31: blanking now
        mi.mov  pc, r0, sf_in
sf_out: in      r1, r0, VID_CTL
        pl.mov  pc, r0, sf_out
        mov     pc, r13

        # The screen's modes (05/12/2026; the colour display's 21/12/2026, ../../doc/colour.md): mode 0, 512 x 256 with one
        # bit a pixel (64 x 32 characters), on every display; with the ULX3S's colour display, modes 1-7 too (VID_CAP's
        # low byte: how many). Programs ask SCR MODE INFO rather than assume.
        # mode_dims (link r6): r1 a mode := its width, r2 height, r3 bits a pixel, C set; not a mode here: 0s, C
        # clear. Uses r4.
mode_dims:
        in      r4, r0, VID_CAP
        and     r4, r0, 0xFF
        z.mov   r4, r0, 1                       # (0 without the colour display: mode 0 only)
        cmp     r1, r4                          # unsigned: negative ones too
        c.mov   pc, r0, md_no
        mov     r4, r1
        mov     r1, r0, 512
        mov     r2, r0, 256
        mov     r3, r0, 1
        cmp     r4, r0
        z.mov   pc, r0, md_ok
        mov     r3, r0, 4                       # 1: 512 x 256, 16 colours
        cmp     r4, r0, 1
        z.mov   pc, r0, md_ok
        mov     r1, r0, 320
        mov     r3, r0, 2                       # 2: 320 x 256, 4
        cmp     r4, r0, 2
        z.mov   pc, r0, md_ok
        mov     r3, r0, 4                       # 3: 320 x 256, 16
        cmp     r4, r0, 3
        z.mov   pc, r0, md_ok
        mov     r1, r0, 160                     # 4: 160 x 256, 16
        cmp     r4, r0, 4
        z.mov   pc, r0, md_ok
        mov     r1, r0, 640
        mov     r2, r0, 400
        mov     r3, r0, 1                       # 5: 640 x 400, 2
        cmp     r4, r0, 5
        z.mov   pc, r0, md_ok
        mov     r3, r0, 2                       # 6: 640 x 400, 4
        cmp     r4, r0, 6
        z.mov   pc, r0, md_ok
        mov     r2, r0, 200                     # 7: 640 x 200, 16
        mov     r3, r0, 4
md_ok:  cmp     r1, r0, 1                       # C set
        mov     pc, r6
md_no:  mov     r1, r0
        mov     r2, r0
        mov     r3, r0
        add     r0, r0                          # C clear
        mov     pc, r6

        # mode_set (link r13): mode r7, of r1 x r2 pixels, r3 bits a pixel (mode_dims'), as SCR SET MODE leaves it but
        # not cleared: the shape, the first screen shown and drawn, text not inverse and white on ink 0, the pen white
        # and stored; with the colour display, SCR_COL set, the mode and starts in it, and the inks the BBC's for the
        # depth (in mode 0, inks 0 and 1 the control register's colours, as on the Tang Nano). Uses r1-r6.
mode_set:
        lsto    r7, SCR_MODE
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        lsto    r1, SCR_COLS
        lsto    r2, SCR_H
        lsr     r2, r2
        lsr     r2, r2
        lsr     r2, r2
        lsto    r2, SCR_ROWS
        lsto    r3, SCR_BPP
        lsto    r0, TXT_INV
        lsto    r0, SCR_TOP
        lsto    r0, SCR_SHOWN
        lsto    r0, SCR_DRAWN
        lsto    r0, TXT_PAPER
        lsto    r0, GRA_ACT
        mov     r1, r0, 1                       # white: ink 1, 3 or 7 (2, 4 or 16 colours)
        cmp     r3, r0, 2
        z.mov   r1, r0, 3
        cmp     r3, r0, 4
        z.mov   r1, r0, 7
        lsto    r1, TXT_PEN
        lsto    r1, GRA_COL
        mov     r1, r0, 1
        lsto    r1, GRA_OP
        in      r1, r0, VID_CAP
        cmp     r1, r0
        nz.mov  r1, r0, 1
        lsto    r1, SCR_COL
        cmp     r1, r0
        z.mov   pc, r13                         # the Tang Nano's display, or none: no more
        out     r7, r0, VID_MODE
        out     r0, r0, VID_DSTART
        out     r0, r0, VID_WSTART
        cmp     r7, r0
        z.mov   pc, r0, ms_0
        mov     r4, r0                          # each ink's colours, by the BBC's numbers: r1 first, r2 second
ms_i:   mov     r1, r4
        cmp     r3, r0, 1
        nz.mov  pc, r0, ms_4
        and     r1, r0, 1                       # 2 colours: black, white
        nz.mov  r1, r0, 7
        mov     pc, r0, ms_s
ms_4:   cmp     r3, r0, 2
        nz.mov  pc, r0, ms_16
        and     r1, r0, 3                       # 4: black, red, yellow, white
        cmp     r1, r0, 3
        z.mov   r1, r0, 7
        cmp     r1, r0, 2
        z.mov   r1, r0, 3
ms_s:   mov     r2, r1                          # steady
        mov     pc, r0, ms_w
ms_16:  mov     r2, r1                          # 16: the eight colours, then eight flashing between a colour
        cmp     r1, r0, 8                       # and its complement
        nc.mov  pc, r0, ms_w
        sub     r1, r0, 8
        mov     r2, r0, 15
        sub     r2, r4
ms_w:   jsr     r6, r0, c12
        out     r1, r4, VID_INK
        mov     r1, r2
        jsr     r6, r0, c12
        out     r1, r4, VID_INK2
        add     r4, r0, 1
        cmp     r4, r0, 16
        nz.mov  pc, r0, ms_i
        mov     pc, r13
ms_0:   in      r1, r0, VID_CTL                 # mode 0: the control register written with other colours, then
        mov     r2, r1                          # its own, so that the display sets inks 0 and 1 to them
        xor     r2, r0, 0x0770
        out     r2, r0, VID_CTL
        out     r1, r0, VID_CTL
        mov     pc, r13

scr_set_mode:                                   # r1 mode: r1 1, C set, the screen cleared (mode_set's); a mode
        PUSH    (r13)                           # the build hasn't: r1 0, C clear, nothing done
        mov     r7, r1
        jsr     r6, r0, mode_dims
        nc.mov  pc, r0, sm_no
        jsr     r13, r0, mode_set
        jsr     r13, r0, txt_clear              # (the colour display's, with SCR_COL set)
        POP     (r13)
        mov     r1, r0, 1
        cmp     r1, r0, 1                       # C set
        mov     pc, r13
sm_no:  POP     (r13)
        mov     r1, r0
        add     r0, r0                          # C clear
        mov     pc, r13
scr_get_mode:                                   # r1 the mode
        lld     r1, SCR_MODE
        mov     pc, r13
        # SCR MODE INFO: r1 mode: r1 width, r2 height, r3 bits a pixel, r4 the screens it has room for, C set; a mode the
        # build hasn't: r1-r3 0, C clear
scr_mode_info:
        jsr     r6, r0, mode_dims
        nc.mov  pc, r13
        in      r4, r0, VID_CAP
        bperm   r4, r4, 0x4432                  # the frame's KB
        cmp     r4, r0
        z.mov   pc, r0, mi_one                  # (the Tang Nano's display, or none)
        bperm   r4, r4, 0x4404
        add     r4, r4
        add     r4, r4                          # its bytes
        cmp     r3, r0, 1
        nz.lsr  r4, r4
        cmp     r3, r0, 4
        z.lsr   r4, r4                          # its eights of pixels
        mov     r6, r1
        lsr     r6, r6
        lsr     r6, r6
        lsr     r6, r6
        mov     r7, r2
        mov     r5, r0                          # a screen's: width / 8 * height
mi_m:   lsr     r6, r6
        c.add   r5, r7
        add     r7, r7
        cmp     r6, r0
        nz.mov  pc, r0, mi_m
        mov     r6, r0
mi_c:   sub     r4, r5
        mi.mov  pc, r0, mi_d
        add     r6, r0, 1
        mov     pc, r0, mi_c
mi_d:   mov     r4, r6
        cmp     r1, r0, 1                       # C set
        mov     pc, r13
mi_one: mov     r4, r0, 1
        cmp     r1, r0, 1
        mov     pc, r13

        # SCR SET SCREENS (21/12/2026): r1 the screen shown, r2 the screen drawn (0 up, fewer than SCR MODE INFO's r4):
        # r1 1, C set; else r1 0, C clear, nothing done. The display changes at its next vertical blanking: wait for
        # it (SCR WAIT FLYBACK) before drawing in the screen that was shown. Text scrolled since SCR SET MODE stays
        # where it is on every screen. SCR SET MODE shows and draws screen 0.
scr_set_screens:
        PUSH    (r13)
        PUSH    (r1)
        PUSH    (r2)
        lld     r1, SCR_MODE
        jsr     r13, r0, scr_mode_info
        POP     (r2)
        POP     (r1)
        cmp     r1, r4
        c.mov   pc, r0, ss_no
        cmp     r2, r4
        c.mov   pc, r0, ss_no
        lsto    r1, SCR_SHOWN
        lsto    r2, SCR_DRAWN
        lld     r1, SCR_COL
        nz.ljsr r13, c_starts
        POP     (r13)
        mov     r1, r0, 1
        cmp     r1, r0, 1
        mov     pc, r13
ss_no:  POP     (r13)
        mov     r1, r0
        add     r0, r0
        mov     pc, r13
scr_get_screens:                                # r1 the screen shown, r2 the screen drawn, r3 how many the mode has
        PUSH    (r13)
        lld     r1, SCR_MODE
        jsr     r13, r0, scr_mode_info
        mov     r3, r4
        lld     r1, SCR_SHOWN
        lld     r2, SCR_DRAWN
        POP     (r13)
        mov     pc, r13

        # SCR SET INK (21/12/2026): r1 ink (0-15), r2 its first colour, r3 its second (0xRGB; the same for a steady one):
        # r1 1, C set; not an ink here: r1 0, C clear. The Tang Nano's display has inks 0 and 1, the background and
        # foreground (TXT SET COLOURS'), each colour's top bits; the second colour is ignored.
scr_set_ink:
        cmp     r1, r0, 16
        c.mov   pc, r0, sink_no
        lld     r4, SCR_COL
        z.mov   pc, r0, sink_t
        out     r2, r1, VID_INK
        out     r3, r1, VID_INK2
sink_ok:  mov     r1, r0, 1
        cmp     r1, r0, 1
        mov     pc, r13
sink_t:   cmp     r1, r0, 2
        c.mov   pc, r0, sink_no
        mov     r7, r1
        mov     r1, r2
        jsr     r6, r0, rgb3                    # r1 := {R, G, B}
        in      r4, r0, VID_CTL
        cmp     r7, r0
        z.mov   pc, r0, sink_0
        and     r4, r0, 0x7F8F                  # ink 1: the foreground, bits 6-4
        add     r1, r1
        add     r1, r1
        add     r1, r1
        add     r1, r1
        or      r4, r1
        out     r4, r0, VID_CTL
        mov     pc, r0, sink_ok
sink_0:   and     r4, r0, 0x78FF                  # ink 0: the background, bits 10-8
        bperm   r1, r1, 0x4404
        or      r4, r1
        out     r4, r0, VID_CTL
        mov     pc, r0, sink_ok
sink_no:  mov     r1, r0
        add     r0, r0
        mov     pc, r13
        # rgb3 (link r6): r1 0xRGB := {R, G, B}, each the top bit of its four. Uses r4, r5.
rgb3:   mov     r5, r0
        mov     r4, r1
        and     r4, r0, 0x800
        nz.or   r5, r0, 4
        mov     r4, r1
        and     r4, r0, 0x080
        nz.or   r5, r0, 2
        and     r1, r0, 0x008
        nz.or   r5, r0, 1
        mov     r1, r5
        mov     pc, r6
        # rgb12 (link r6): r1 {R, G, B} := 0xRGB. Uses r5.
rgb12:  mov     r5, r0
        lsr     r1, r1
        c.or    r5, r0, 0x00F
        lsr     r1, r1
        c.or    r5, r0, 0x0F0
        lsr     r1, r1
        c.or    r5, r0, 0xF00
        mov     r1, r5
        mov     pc, r6

        # SCR GET INK: r1 ink: r1 its first colour, r2 its second, C set; not an ink here: r1 0, C clear
scr_get_ink:
        cmp     r1, r0, 16
        c.mov   pc, r0, sink_no
        lld     r4, SCR_COL
        z.mov   pc, r0, gi_t
        in      r2, r1, VID_INK2
        in      r1, r1, VID_INK
        cmp     r1, r1                          # C set (equal)
        mov     pc, r13
gi_t:   cmp     r1, r0, 2
        c.mov   pc, r0, sink_no
        in      r4, r0, VID_CTL
        lsr     r4, r4
        lsr     r4, r4
        lsr     r4, r4
        lsr     r4, r4                          # the foreground in bits 2-0
        cmp     r1, r0
        z.bperm r4, r4, 0x4441                  # ink 0: the background
        and     r4, r0, 7
        mov     r1, r4
        jsr     r6, r0, rgb12
        mov     r2, r1
        cmp     r1, r1
        mov     pc, r13

scr_set_border:                                 # SCR SET BORDER (21/12/2026): r1 the border's colour, 0xRGB
        lld     r4, SCR_COL
        z.mov   pc, r0, sb_t
        out     r1, r0, VID_BORDER
        mov     pc, r13
sb_t:   jsr     r6, r0, rgb3                    # the Tang Nano's: the top bits, the control register's bits 14-12
        in      r4, r0, VID_CTL
        and     r4, r0, 0x0FFF
        bperm   r1, r1, 0x4404
        add     r1, r1
        add     r1, r1
        add     r1, r1
        add     r1, r1
        or      r4, r1
        out     r4, r0, VID_CTL
        mov     pc, r13

scr_set_flashing:                               # SCR SET FLASHING (21/12/2026): r1, r2 the frames (1-255) each of a
        and     r1, r0, 0xFF                    # flashing ink's colours is shown (the colour display's; 25 and 25 at
        and     r2, r0, 0xFF                    # reset). The Tang Nano's display hasn't flashing inks
        bperm   r2, r2, 0x4404
        or      r1, r2
        out     r1, r0, VID_FLASH
        mov     pc, r13

        # ---------------------------------------------------------------- IO: I/O for BCPL
io_in:                                          # r1 port: r1 := its value
        in      r1, r1
        mov     pc, r13
io_out:                                         # r1 port, r2 value
        out     r2, r1
        mov     pc, r13
io_in_block:                                    # r1 port, r2 address, r3 n: n ports from port on to memory
        cmp     r3, r0
        z.mov   pc, r13
ib_l:   in      r5, r1
        add     r1, r0, 1
        sto     r5, r2
        add     r2, r0, 1
        sub     r3, r0, 1
        nz.mov  pc, r0, ib_l
        mov     pc, r13
io_out_block:                                   # r1 port, r2 address, r3 n: memory to n ports from port on
        cmp     r3, r0
        z.mov   pc, r13
ob_l:   ld      r5, r2
        add     r2, r0, 1
        out     r5, r1
        add     r1, r0, 1
        sub     r3, r0, 1
        nz.mov  pc, r0, ob_l
        mov     pc, r13
io_fill:                                        # r1 port, r2 value, r3 n: value to n ports from port on
        mov     r4, r3
        mov     r3, r2
        cmp     r4, r0
        z.mov   pc, r13
fill_go:                                        # r1 port, r3 value, r4 n (n > 0)
        out     r3, r1
        add     r1, r0, 1
        sub     r4, r0, 1
        nz.mov  pc, r0, fill_go
        mov     pc, r13
