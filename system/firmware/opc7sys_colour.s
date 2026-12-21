        # opc7sys_colour.s - the TXT and GRA calls on the ULX3S's colour display (opc7_video_col.v, ../../doc/colour.md;
        # 21/12/2026), in the boot ROM after opc7sys_screen.s, whose routines come here while SCR_COL is set (a display
        # whose 0x46 isn't 0, in any of its modes). Text and graphics go through the window, 0x8000 up: eight pixels
        # a port, the port of x, y at cols * y + x / 8 from the drawing start, any depth; VID_DRAW (0x43) says what a
        # write does: text writes its glyph's rows in both colours (kind 1, the pen for a 1, the paper for a 0), and
        # graphics the pen's points (kind 2, by the action). The mode's shape is in SCR_COLS, SCR_ROWS, SCR_H and
        # SCR_BPP (mode_set). Text scrolls by the starts (SCR_TOP), but in mode 0 by moving the frame, as on the
        # Tang Nano, so that programs that write it at 0x1000 or 0x4000 still see the screen there. Each call: link
        # r13, arguments in r1-r5, may change r1-r7 and the flags.

        # ---------------------------------------------------------------- helpers
        # c_tpp (link r6): VID_DRAW for text: kind 1, the pen and paper (swapped if TXT_INV). Uses r1-r3.
c_tpp:  lld     r1, TXT_PEN
        lld     r2, TXT_PAPER
        lld     r3, TXT_INV
        z.mov   pc, r0, ctp_g
        mov     r3, r1
        mov     r1, r2
        mov     r2, r3
ctp_g:  bperm   r2, r2, 0x4404                  # paper << 8
        or      r1, r2
        movt    r1, r0, 1                       # kind 1
        out     r1, r0, VID_DRAW
        mov     pc, r6

        # c_mulcols (link r6): r1 := r1 * SCR_COLS. Uses r2, r3.
c_mulcols:
        lld     r3, SCR_COLS
        mov     r2, r0
cmc_l:  lsr     r3, r3
        c.add   r2, r1
        add     r1, r1
        cmp     r3, r0
        nz.mov  pc, r0, cmc_l
        mov     r1, r2
        mov     pc, r6

        # c_zero (link r13): r4 ports from r5 on (r4 a multiple of 4, not 0) to the text's paper. Uses r1-r6.
c_zero: jsr     r6, r0, c_tpp
cz_l:   out     r0, r5, VID_WIN
        out     r0, r5, VID_WIN + 1
        out     r0, r5, VID_WIN + 2
        out     r0, r5, VID_WIN + 3
        add     r5, r0, 4
        sub     r4, r0, 4
        nz.mov  pc, r0, cz_l
        mov     pc, r13

        # c_clrrow (link r13): text row r1 to the paper. Uses r1-r6.
c_clrrow:
        add     r1, r1
        add     r1, r1
        add     r1, r1                          # its first line of pixels
        jsr     r6, r0, c_mulcols
        mov     r5, r1
        lld     r4, SCR_COLS
        add     r4, r4
        add     r4, r4
        add     r4, r4                          # 8 lines of ports
        mov     pc, r0, c_zero

        # c_starts (link r13): the display and drawing starts from SCR_TOP, SCR_SHOWN and SCR_DRAWN (a screen is
        # SCR_COLS * SCR_H ports). Uses r1-r5.
c_starts:
        lld     r1, SCR_H
        jsr     r6, r0, c_mulcols               # r1: a screen
        lmov    r3, 0x1FFFF
        lld     r4, SCR_TOP
        lld     r5, SCR_SHOWN
        mov     r2, r4
cst_a:  sub     r5, r0, 1
        mi.mov  pc, r0, cst_b
        add     r2, r1
        mov     pc, r0, cst_a
cst_b:  and     r2, r3
        out     r2, r0, VID_DSTART              # (the display takes it in its next vertical blanking)
        lld     r5, SCR_DRAWN
        mov     r2, r4
cst_c:  sub     r5, r0, 1
        mi.mov  pc, r0, cst_d
        add     r2, r1
        mov     pc, r0, cst_c
cst_d:  and     r2, r3
        out     r2, r0, VID_WSTART
        mov     pc, r13

        # c12 (link r6): r1 a colour by the BBC's numbers (1 red, 2 green, 4 blue) := 0xRGB. Uses r5.
c12:    mov     r5, r0
        lsr     r1, r1
        c.or    r5, r0, 0xF00
        lsr     r1, r1
        c.or    r5, r0, 0x0F0
        lsr     r1, r1
        c.or    r5, r0, 0x00F
        mov     r1, r5
        mov     pc, r6

        # ---------------------------------------------------------------- TXT
        # c_glyph (link r13): character r1 drawn at cursor r4 (col + 256 * row; kept): its 8 rows of pixels, a port
        # each, cols apart. Uses r1-r3, r5-r7.
c_glyph:
        add     r1, r1
        ld      r5, r1, FONT                    # rows 0-3, the first in the top byte
        ld      r7, r1, FONT + 1                # rows 4-7
        jsr     r6, r0, c_tpp
        bperm   r1, r4, 0x4441                  # the row
        and     r1, r0, 0x3F
        add     r1, r1
        add     r1, r1
        add     r1, r1
        jsr     r6, r0, c_mulcols
        mov     r3, r4
        and     r3, r0, 0x7F
        add     r3, r1                          # the port of its top row
        lld     r2, SCR_COLS
        bperm   r1, r5, 0x4443
        out     r1, r3, VID_WIN
        add     r3, r2
        bperm   r1, r5, 0x4442
        out     r1, r3, VID_WIN
        add     r3, r2
        bperm   r1, r5, 0x4441
        out     r1, r3, VID_WIN
        add     r3, r2
        out     r5, r3, VID_WIN                 # (the window takes bits 7-0)
        add     r3, r2
        bperm   r1, r7, 0x4443
        out     r1, r3, VID_WIN
        add     r3, r2
        bperm   r1, r7, 0x4442
        out     r1, r3, VID_WIN
        add     r3, r2
        bperm   r1, r7, 0x4441
        out     r1, r3, VID_WIN
        add     r3, r2
        out     r7, r3, VID_WIN
        mov     pc, r13

        # TXT OUTPUT RAW, as opc7sys_screen.s's, the line SCR_COLS long: a col of SCR_COLS is a line just filled
c_output_raw:
        and     r1, r0, 0xFF
        in      r4, r0, VID_CUR
        cmp     r1, r0, 32
        nc.mov  pc, r0, co_ctl
        mov     r5, r4
        and     r5, r0, 0x7F
        lld     r6, SCR_COLS
        cmp     r5, r6                          # the line is full: its new line first
        nc.mov  pc, r0, co_draw
        PUSH    (r13)
        PUSH    (r1)
        jsr     r13, r0, c_newline
        POP     (r1)
        POP     (r13)
co_draw:
        PUSH    (r13)
        jsr     r13, r0, c_glyph                # (keeps r4)
        POP     (r13)
        add     r4, r0, 1
        out     r4, r0, VID_CUR
        mov     pc, r13
co_ctl: cmp     r1, r0, 10
        z.mov   pc, r0, c_newline
        cmp     r1, r0, 13
        z.mov   pc, r0, co_cr
        cmp     r1, r0, 12
        z.mov   pc, r0, c_clear
        cmp     r1, r0, 9
        z.mov   pc, r0, co_tab
        cmp     r1, r0, 8
        nz.mov  pc, r13
        mov     r5, r4                          # backspace: back a column; from the first, to the last of the
        and     r5, r0, 0x7F                    # row above; not past the top left
        z.mov   pc, r0, co_bsup
        sub     r4, r0, 1
        out     r4, r0, VID_CUR
        mov     pc, r13
co_bsup:
        cmp     r4, r0, 0x0100
        nc.mov  pc, r13
        sub     r4, r0, 0x0101
        lld     r5, SCR_COLS
        add     r4, r5
        out     r4, r0, VID_CUR
        mov     pc, r13
co_cr:  and     r4, r0, 0x3F00
        out     r4, r0, VID_CUR
        mov     pc, r13
co_tab: mov     r5, r4                          # to the next multiple of 8, or the line's end (20 columns)
        and     r5, r0, 0x7F
        lld     r6, SCR_COLS
        cmp     r5, r6
        c.mov   pc, r13                         # (full already)
        or      r4, r0, 7
        add     r4, r0, 1
        mov     r5, r4
        and     r5, r0, 0x7F
        cmp     r5, r6
        nc.mov  pc, r0, co_t2
        and     r4, r0, 0x3F00
        or      r4, r6
co_t2:  out     r4, r0, VID_CUR
        mov     pc, r13

        # c_newline (link r13): the start of the next line, scrolling at the bottom; r4 := the cursor
c_newline:
        and     r4, r0, 0x3F00
        add     r4, r0, 0x0100
        lld     r5, SCR_ROWS
        bperm   r5, r5, 0x4404
        cmp     r4, r5
        z.mov   pc, r0, cn_s
        out     r4, r0, VID_CUR
        mov     pc, r13
cn_s:   PUSH    (r13)
        jsr     r13, r0, c_scroll
        POP     (r13)
        lld     r4, SCR_ROWS
        sub     r4, r0, 1
        bperm   r4, r4, 0x4404
        out     r4, r0, VID_CUR
        mov     pc, r13

        # TXT SCROLL: up a text line, the bottom one to the paper. The starts move a text line on; in mode 0 the
        # frame is moved instead, by words (as opc7sys_screen.s's) if the first screen is drawn, else through the window
c_scroll:
        lld     r1, SCR_MODE
        z.mov   pc, r0, cs_0
        lld     r1, SCR_COLS
        add     r1, r1
        add     r1, r1
        add     r1, r1
        lld     r2, SCR_TOP
        add     r2, r1
        lmov    r3, 0x1FFFF
        and     r2, r3
        lsto    r2, SCR_TOP
        PUSH    (r13)
        jsr     r13, r0, c_starts
        POP     (r13)
cs_clr: lld     r1, SCR_ROWS
        sub     r1, r0, 1
        mov     pc, r0, c_clrrow
cs_0:   lld     r1, SCR_DRAWN
        nz.mov  pc, r0, cs_w
        mov     r1, r0
cs_l:   in      r2, r1, 0x1080
        in      r3, r1, 0x1081
        in      r4, r1, 0x1082
        in      r5, r1, 0x1083
        out     r2, r1, 0x1000
        out     r3, r1, 0x1001
        out     r4, r1, 0x1002
        out     r5, r1, 0x1003
        add     r1, r0, 4
        cmp     r1, r0, 3968
        nz.mov  pc, r0, cs_l
        mov     pc, r0, cs_clr
cs_w:   out     r0, r0, VID_DRAW                # the pixels themselves
        mov     r1, r0
        mov     r6, r0, 15872                   # 248 lines of 64 ports
cs_wl:  in      r2, r1, VID_WIN + 512
        out     r2, r1, VID_WIN
        add     r1, r0, 1
        cmp     r1, r6
        nz.mov  pc, r0, cs_wl
        mov     pc, r0, cs_clr

c_clear:                                        # TXT CLEAR: the screen to the paper, the cursor to the top left
        out     r0, r0, VID_CUR
        lld     r1, SCR_H
        jsr     r6, r0, c_mulcols
        mov     r4, r1
        mov     r5, r0
        mov     pc, r0, c_zero

c_draw_char:                                    # TXT DRAW CHAR: r1 character, r2 col, r3 row
        bperm   r4, r3, 0x4404
        and     r2, r0, 0x7F
        add     r4, r2
        and     r4, r0, 0x3F7F
        and     r1, r0, 0xFF
        mov     pc, r0, c_glyph

c_set_cursor:                                   # TXT SET CURSOR: r1 col, r2 row
        bperm   r2, r2, 0x4404
        and     r2, r0, 0x3F00
        and     r1, r0, 0x7F
        or      r1, r2
        out     r1, r0, VID_CUR
        mov     pc, r13

        # ---------------------------------------------------------------- GRA
        # c_gval (link r6): r4 := VID_DRAW for GRA PLOT's mode r3 (not 5): 0 clear (ink 0), 2 invert, 4 the pen
        # (GRA_COL by GRA_ACT), else set (ink 1). Uses r3.
c_gval: mov     r4, r0
        movt    r4, r0, 2                       # kind 2, ink 0 stored
        cmp     r3, r0
        z.mov   pc, r6
        movt    r4, r0, 0x42                    # invert
        cmp     r3, r0, 2
        z.mov   pc, r6
        cmp     r3, r0, 4
        z.mov   pc, r0, cgv_p
        mov     r4, r0, 1
        movt    r4, r0, 2                       # ink 1 stored
        mov     pc, r6
cgv_p:  lld     r4, GRA_ACT
        cmp     r4, r0, 5
        c.mov   r4, r0, 5                       # (5 up: nothing)
        bperm   r4, r4, 0x4044
        add     r4, r4
        add     r4, r4
        add     r4, r4
        add     r4, r4                          # << 20
        lld     r3, GRA_COL
        and     r3, r0, 15
        or      r4, r3
        lmov    r3, 0x20000
        or      r4, r3
        mov     pc, r6

c_plot:                                         # GRA PLOT
        mov     r5, r13
        # c_plot_core (link r5): r1 x, r2 y, r3 the mode; a point off the screen left out. Uses r1-r4 (keeps r6, r7:
        # it is line_core's point routine)
c_plot_core:
        cmp     r3, r0, 5
        z.mov   pc, r5
        PUSH    (r6)
        PUSH    (r7)
        lld     r7, SCR_COLS
        mov     r4, r7
        add     r4, r4
        add     r4, r4
        add     r4, r4
        cmp     r1, r4                          # unsigned: negative ones too
        c.mov   pc, r0, cp_x
        lld     r4, SCR_H
        cmp     r2, r4
        c.mov   pc, r0, cp_x
        jsr     r6, r0, c_gval
        out     r4, r0, VID_DRAW
        mov     r4, r0                          # y * cols
cp_m:   lsr     r7, r7
        c.add   r4, r2
        add     r2, r2
        cmp     r7, r0
        nz.mov  pc, r0, cp_m
        mov     r2, r1
        and     r2, r0, 7
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        add     r4, r1
        mov     r1, r0, 0x80                    # its pixel: 0x80 >> (x mod 8)
cp_s:   sub     r2, r0, 1
        mi.mov  pc, r0, cp_o
        lsr     r1, r1
        mov     pc, r0, cp_s
cp_o:   out     r1, r4, VID_WIN
cp_x:   POP     (r7)
        POP     (r6)
        mov     pc, r5

c_test:                                         # GRA TEST: r1 x, r2 y: r1 := the pixel's ink (0 off the screen)
        lld     r7, SCR_COLS
        mov     r4, r7
        add     r4, r4
        add     r4, r4
        add     r4, r4
        cmp     r1, r4
        c.mov   pc, r0, ctt_no
        lld     r4, SCR_H
        cmp     r2, r4
        c.mov   pc, r0, ctt_no
        mov     r4, r0
ctt_m:  lsr     r7, r7
        c.add   r4, r2
        add     r2, r2
        cmp     r7, r0
        nz.mov  pc, r0, ctt_m
        mov     r2, r1
        lsr     r1, r1
        lsr     r1, r1
        lsr     r1, r1
        add     r4, r1
        in      r3, r4, VID_WIN                 # its eight pixels, the leftmost at the top
        not     r2, r2
        and     r2, r0, 7                       # the pixels after it
        lld     r5, SCR_BPP
ctt_s:  sub     r2, r0, 1
        mi.mov  pc, r0, ctt_k
        mov     r6, r5
ctt_b:  lsr     r3, r3
        sub     r6, r0, 1
        nz.mov  pc, r0, ctt_b
        mov     pc, r0, ctt_s
ctt_k:  mov     r1, r0, 1
        cmp     r5, r0, 2
        z.mov   r1, r0, 3
        cmp     r5, r0, 4
        z.mov   r1, r0, 15
        and     r1, r3
        mov     pc, r13
ctt_no: mov     r1, r0
        mov     pc, r13

c_line:                                         # GRA LINE: opc7sys_screen.s's, with c_plot_core
        lmov    r6, c_plot_core
        mov     pc, r0, line_core

        # c_span (link r13): row r2's points from x r1 to x r3 (r1 <= r3; the screen's part of them), in mode r4: the
        # first and last ports in part, those between whole. Uses r1-r7.
c_span: cmp     r4, r0, 5
        z.mov   pc, r13
        lld     r5, SCR_H
        cmp     r2, r5                          # a row off the screen (negative ones too)
        c.mov   pc, r13
        mov     r5, r1
        mov     r7, r3
        mov     r3, r4
        jsr     r6, r0, c_gval
        out     r4, r0, VID_DRAW
        cmp     r5, r0
        mi.mov  r5, r0                          # from max(x0, 0)
        lld     r1, SCR_COLS
        mov     r6, r1
        add     r1, r1
        add     r1, r1
        add     r1, r1
        sub     r1, r0, 1
        scmp    r1, r7
        mi.mov  r7, r1                          # to min(x1, width - 1)
        mov     r1, r7
        sub     r1, r5
        mi.mov  pc, r13                         # nothing left
        mov     r4, r0                          # the row's first port: y * cols
csp_m:  lsr     r6, r6
        c.add   r4, r2
        add     r2, r2
        cmp     r6, r0
        nz.mov  pc, r0, csp_m
        mov     r1, r0, 0xFF                    # the first port's pixels: 0xFF >> x0 mod 8
        mov     r3, r5
        and     r3, r0, 7
csp_a:  sub     r3, r0, 1
        mi.mov  pc, r0, csp_b
        lsr     r1, r1
        mov     pc, r0, csp_a
csp_b:  mov     r2, r0, 0x7F                    # the last's: not (0x7F >> x1 mod 8)
        mov     r3, r7
        and     r3, r0, 7
csp_c:  sub     r3, r0, 1
        mi.mov  pc, r0, csp_d
        lsr     r2, r2
        mov     pc, r0, csp_c
csp_d:  xor     r2, r0, 0xFF
        lsr     r5, r5
        lsr     r5, r5
        lsr     r5, r5
        add     r5, r4
        lsr     r7, r7
        lsr     r7, r7
        lsr     r7, r7
        add     r7, r4
        cmp     r5, r7
        nz.mov  pc, r0, csp_e
        and     r1, r2                          # one port
        out     r1, r5, VID_WIN
        mov     pc, r13
csp_e:  out     r1, r5, VID_WIN
        mov     r1, r0, 0xFF
csp_f:  add     r5, r0, 1
        cmp     r5, r7
        z.mov   pc, r0, csp_g
        out     r1, r5, VID_WIN
        mov     pc, r0, csp_f
csp_g:  out     r2, r7, VID_WIN
        mov     pc, r13

        # GRA FILL RECT: as opc7sys_screen.s's, a span a row
c_fill_rect:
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
cfr_l:  ld      r1, r14, 2
        mov     r2, r8
        mov     r3, r10
        ld      r4, r14, 1
        jsr     r13, r0, c_span
        add     r8, r0, 1
        cmp     r8, r9
        mi.mov  pc, r0, cfr_l
        POP     (r5)
        POP     (r1)
        POP     (r13)
        POP     (r10)
        POP     (r9)
        POP     (r8)
        mov     pc, r13

        # GRA FILL TRIANGLE: as opc7sys_screen.s's, with a table of 400 rows (800 words of stack)
c_fill_triangle:
        PUSH    (r8)
        PUSH    (r9)
        PUSH    (r13)
        PUSH    (r2)                            # the mode
        mov     r8, r1                          # the points
        mov     r14, r14, -800                  # the table: row y at r14 + 1 + 2y
        mov     r9, r14, 1
        mov     r1, r0, 400
        mov     r2, r0, -1
        lsr     r3, r2                          # 0x7FFFFFFF: no least x yet
        not     r4, r3                          # 0x80000000: no greatest
cft_i:  sto     r3, r9
        sto     r4, r9, 1
        add     r9, r0, 2
        sub     r1, r0, 1
        nz.mov  pc, r0, cft_i
        lmov    r6, c_tri_rec
        mov     r5, r14, 1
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
cft_r:  ld      r1, r9
        ld      r3, r9, 1
        scmp    r3, r1
        mi.mov  pc, r0, cft_n                   # none in this row
        mov     r2, r8
        ld      r4, r14, 801                    # the mode
        jsr     r13, r0, c_span
cft_n:  add     r9, r0, 2
        add     r8, r0, 1
        cmp     r8, r0, 400
        nz.mov  pc, r0, cft_r
        mov     r14, r14, 800
        POP     (r2)
        POP     (r13)
        POP     (r9)
        POP     (r8)
        mov     pc, r13

        # c_tri_rec (link r5): the point r1 x, r2 y into the table at r3 (its row's least and greatest x)
c_tri_rec:
        cmp     r2, r0, 400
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
