        # opc7sys_rom.s - the OPC7 system's firmware: the jump block's KL, SIO and CON calls, reset's
        # sys_init, the interrupt handler and the bridge for BCPL (28/11/2026; the jump block's design is
        # ../../doc/jumpblock.md). Assembled into the boot ROM after opc7sys_defs.s, opc7sys_slots.s and
        # opc7sys_loader.s, then opc7sys_screen.s (TXT, GRA, SCR and IO) continues from here,
        # opc7sys_jump.s (the slots) and opc7sys_font.s.
        #
        # Calls (ljsr r13, <slot>): arguments in r1-r5, results in r1, r2, r3; the carry flag set for done
        # or found, clear for not, where a call can fail or find nothing. A call may change r1-r7 and the
        # flags and keeps the rest; the SIO and CON calls, KL TIME PLEASE and KL CYCLES change only r1, r2
        # and the flags, so that the syslib's wrch and rdch can be them.

        ORG     0x0A00

        # ---------------------------------------------------------------- KL: the kernel
kl_version:                            # r1 the jump block's version, r2 the platform
        lmov    r1, KL_VERSION_NO
        lmov    r2, PLATFORM_ID
        mov     pc, r13
kl_time_please:                        # r1 milliseconds since reset
        lld     r1, TICKS
        mov     pc, r13
kl_time_set:                           # r1 milliseconds
        lsto    r1, TICKS
        mov     pc, r13
kl_delay:                              # wait r1 ms (interrupts must be on); uses r2, r3
        lld     r2, TICKS
kd_l:   lld     r3, TICKS
        sub     r3, r2
        cmp     r3, r1                 # unsigned: C set when r3 >= r1
        nc.mov  pc, r0, kd_l
        mov     pc, r13
kl_cycles:                             # r1 cycles since reset
        in      r1, r0, TIM_CYCLES
        mov     pc, r13
kl_clock:                              # r1 the clock in kHz
        in      r1, r0, TIM_CLOCK
        mov     pc, r13
kl_flush_caches:                       # r1 bit 0 the instruction cache, bit 1 the data cache
        out     r1, r0, CACHE_CTL
        mov     pc, r13

        # KL SET VECTOR: r1 a call's slot, r2 the new routine; r1 := the old one, C set. Not a slot: r1 0,
        # C clear. A slot is `lld pc, JV + k`; k comes from its pack's word in jb_packs (opc7sys_jump.s, in
        # the tables: its calls << 16 | its first k), not from the slot's own word, as the ROM is never read
        # as data (14/12/2026).
kl_set_vector:
        mov     r3, r1
        sub     r3, r0, 0x0800
        cmp     r3, r0, 0x0200
        c.mov   pc, r0, sv_no          # not in the jump block
        mov     r5, r3
        and     r5, r0, 0x1F           # r5: its place in its pack
        lsr     r3, r3
        lsr     r3, r3
        lsr     r3, r3
        lsr     r3, r3
        lsr     r3, r3                 # r3: the pack
        ld      r4, r3, jb_packs - TBL
        bperm   r3, r4, 0x4432         # the pack's calls
        cmp     r5, r3
        c.mov   pc, r0, sv_no          # not one of them
        bperm   r4, r4, 0x4410         # the pack's first k
        add     r4, r5
        lmov    r3, JV
        add     r3, r4                 # JV + k
        ld      r1, r3                 # the old routine
        sto     r2, r3
        SEC     ()
        mov     pc, r13
sv_no:  mov     r1, r0
        CLC     ()
        mov     pc, r13

        # KL SET INTERRUPT: r1 a source (0-7, not 1, the tick's timer, nor 4, the keyboard; 8 the CPU's
        # second interrupt line, 14/12/2026), r2 a program's handler for it (0: none); r1 := the old one,
        # C set (C clear, r1 0, for a source it can't have). A source with a handler is enabled, one
        # without masked off (source 8: INT2_CTL). The handler is called (link r13) with r1 the source and
        # interrupts off; it must clear its event (or read the UART, for its sources; at the device, for
        # source 8) and may change r1-r4 and the flags only.
kl_set_interrupt:
        cmp     r1, r0, 8
        z.mov   pc, r0, si_2
        c.mov   pc, r0, sv_no
        cmp     r1, r0, 1
        z.mov   pc, r0, sv_no
        cmp     r1, r0, 4              # the keyboard's (opc7sys_km.s)
        z.mov   pc, r0, sv_no
        getpsr  r7, psr                # interrupts off while the table and the mask change
        putpsr  psr, r0
        lmov    r3, INT_H
        add     r3, r1
        ld      r1, r3
        sto     r2, r3
        PUSH    (r13)
        PUSH    (r1)
        jsr     r13, r0, int_mask_of   # the mask for the handlers now
        out     r1, r0, INT_MASK
        POP     (r1)
        POP     (r13)
        putpsr  psr, r7
        SEC     ()
        mov     pc, r13
si_2:   getpsr  r7, psr                # source 8: its handler and its line's enable
        putpsr  psr, r0
        lld     r1, INT2_H
        lsto    r2, INT2_H
        mov     r3, r0
        cmp     r2, r0
        nz.mov  r3, r0, 1
        out     r3, r0, INT2_CTL
        putpsr  psr, r7
        SEC     ()
        mov     pc, r13

        # int_mask_of (link r13): r1 := sources 1 (the tick) and 4 (the keyboard), and every source with a
        # handler; uses r2, r3
int_mask_of:
        mov     r1, r0
        mov     r2, r0, 7
im_l:   add     r1, r1
        lmov    r3, INT_H
        add     r3, r2
        ld      r3, r3
        nz.or   r1, r0, 1
        sub     r2, r0, 1
        pl.mov  pc, r0, im_l
        or      r1, r0, 0x12
        mov     pc, r13

        # ---------------------------------------------------------------- SIO: the UART
sio_read_char:                         # r1 a byte, C set; none: r1 -1, C clear
        in      r1, r0, UART_ST
        and     r1, r0, 0x02
        z.mov   pc, r0, sr_none
        in      r1, r0, UART_DATA
        SEC     ()
        mov     pc, r13
sr_none:
        mov     r1, r0, -1
        CLC     ()
        mov     pc, r13
sio_wait_char:                         # r1 the next byte, waiting for it
        in      r1, r0, UART_ST
        and     r1, r0, 0x02
        z.mov   pc, r0, sio_wait_char
        in      r1, r0, UART_DATA
        mov     pc, r13
sio_write_char:                        # r1 a byte, waiting for room; uses r2
        in      r2, r0, UART_ST
        and     r2, r0, 0x01
        z.mov   pc, r0, sio_write_char
        out     r1, r0, UART_DATA
        mov     pc, r13
sio_test:                              # r1 the status: bit 0 room to send, bit 1 a byte has come
        in      r1, r0, UART_ST
        mov     pc, r13
sio_flush:                             # empty both FIFOs
        out     r0, r0, UART_ST
        mov     pc, r13

        # ---------------------------------------------------------------- CON: the console
        # CON WRCH: r1 to the outputs CON_OUT has (CON SET OUTPUT; at reset and at each g the UART and any screen),
        # through their slots; uses r2
con_wrch:
        lld     r2, CON_OUT
        cmp     r2, r0, 1
        z.lmov  pc, SIO_WRITE_CHAR     # the UART alone (no display)
        and     r2, r0, 2
        z.mov   pc, r0, cw_uart
        PUSH    (r13)                  # the screen too: TXT OUTPUT keeps r1-r7 (09/12/2026)
        ljsr    r13, TXT_OUTPUT
        POP     (r13)
cw_uart:
        lld     r2, CON_OUT
        and     r2, r0, 1
        nz.lmov pc, SIO_WRITE_CHAR
        mov     pc, r13
con_rdch:                              # r1 the next character from the console's inputs, waiting for one
        PUSH    (r13)
cr_l:   ljsr    r13, CON_READ_CHAR
        nc.mov  pc, r0, cr_l
        POP     (r13)
        mov     pc, r13
con_read_char:                         # r1 a character, C set; none: r1 -1, C clear: the keyboard's, else the UART's
        PUSH    (r13)
        ljsr    r13, KM_READ_CHAR
        POP     (r13)                  # (keeps C)
        c.mov   pc, r13
        lmov    pc, SIO_READ_CHAR
con_set_output:                        # r1 the outputs (bit 0 the UART, bit 1 the screen); r1 := the old ones
        lld     r2, CON_OUT
        lsto    r1, CON_OUT
        mov     r1, r2
        mov     pc, r13
        # CON TEST ESCAPE (22/12/2026): r1 1, C set if Esc came since the last call, from the keyboard or the UART, else
        # 0, C clear. The UART has no interrupt, so its waiting bytes are taken into the keyboard's buffer first, while it
        # has room (CON READ CHAR reads that first, so they stay in order; the rest wait in the UART's FIFO), an Esc among
        # them setting KM_ESC as the keyboard's does; then KM TEST ESCAPE's flag, read and cleared. Interrupts are off
        # while the buffer grows (the keyboard's handler adds to it too). Changes r1-r2; keeps r3-r7, as the
        # other CON calls do (for the syslib).
con_test_escape:
        PUSH    (r3)
        PUSH    (r4)
        PUSH    (r5)
        getpsr  r3, psr
        putpsr  psr, r0
ct_l:   lld     r1, KM_HEAD
        mov     r2, r1
        add     r2, r0, 1
        and     r2, r0, 15
        lld     r4, KM_TAIL
        cmp     r2, r4
        z.mov   pc, r0, ct_t           # full
        in      r4, r0, UART_ST
        and     r4, r0, 0x02
        z.mov   pc, r0, ct_t           # nothing waiting
        in      r4, r0, UART_DATA
        lmov    r5, KM_BUF
        add     r5, r1
        sto     r4, r5
        lsto    r2, KM_HEAD
        cmp     r4, r0, 27
        nz.mov  pc, r0, ct_l
        mov     r4, r0, 1
        lsto    r4, KM_ESC
        mov     pc, r0, ct_l
ct_t:   putpsr  psr, r3
        POP     (r5)
        POP     (r4)
        POP     (r3)
        mov     pc, r0, km_test_escape

        # ---------------------------------------------------------------- reset and g
        # sys_init (link r13), called by the loader at reset: the jump block (jb_init), then the 1 kHz tick
        # (timer 1, source 1) and interrupts on. Uses r1-r3.
sys_init:
        lsto    r0, TICKS
        lsto    r0, SD_STATE           # the card not started (kept at g: a program needn't start it again)
        PUSH    (r13)
        jsr     r13, r0, jb_init
        POP     (r13)
        in      r1, r0, TIM_CLOCK      # kHz: the cycles in 1 ms
        out     r1, r0, TIM1_PERIOD
        mov     r1, r0, 1              # run, periodic
        out     r1, r0, TIM1_CTL
        putpsr  psr, r0, EI_MASK       # interrupts on (the flags cleared)
        mov     pc, r13

        # jb_init (link r13), at reset and at the loader's g: the tables in RAM, every vector to its routine, CON WRCH to the
        # UART and, with a display, the screen (22/12/2026; the UART alone before), no programs' interrupt handlers
        # (only the tick and the keyboard enabled), the keyboard's buffer empty, CLI_RUN clear (a program halts
        # at its end), and whether there is a display (SCR_FLAG): all of the system space a program relies on,
        # so that it is right however RAM was left (30/11/2026: a z of all RAM had cleared SCR_FLAG). Uses r1-r3.
jb_init:
        mov     r1, r0, 2              # the write protection off (and its dropped flag cleared) for the copy
        out     r1, r0, MEM_PROT
        mov     r1, r0                 # the tables: the table ROM to RAM from 0 (opc7sys_defs.s), so that the
ji_t:   in      r2, r1, IOROM          # boot ROM is never read as data (14/12/2026); at reset and each g, as
        sto     r2, r1                 # the vectors (a copy in RAM can't then be left wrong)
        add     r1, r0, 1
        cmp     r1, r0, IOROM_WORDS
        nz.mov  pc, r0, ji_t
        mov     r1, r0, 1              # then on: stores to the tables are ignored (MEM_PROT; TXT SET MATRIX
        out     r1, r0, MEM_PROT       # is the way to change the font)
        in      r1, r0, VID_CTL        # 0 without a display (0x0071 at reset with one, and the loader's
        and     r1, r0, 0x7FFF         # 0x0073 at g)
        nz.mov  r1, r0, 1
        lsto    r1, SCR_FLAG
        lmov    r2, JV
        mov     r1, r0
ji_v:   ld      r3, r1, jb_defaults - TBL   # (the copy in RAM)
        sto     r3, r2
        add     r2, r0, 1
        add     r1, r0, 1
        cmp     r1, r0, JB_N
        nz.mov  pc, r0, ji_v
        lld     r1, SCR_FLAG           # the console: the UART, and the screen if there is one (as the boot's was
        add     r1, r1                 # before 22/12/2026, when g's was the UART alone)
        add     r1, r0, 1
        lsto    r1, CON_OUT
        lsto    r0, CLI_RUN            # no CLI: a program's end halts
        mov     r1, r0, 0x12           # the tick and the keyboard alone, before the handlers go
        out     r1, r0, INT_MASK
        PUSH    (r13)
        jsr     r13, r0, km_init       # the keyboard's buffer and decoder empty (opc7sys_km.s)
        POP     (r13)
        lmov    r2, INT_H
        mov     r1, r0, 8
ji_h:   sto     r0, r2
        add     r2, r0, 1
        sub     r1, r0, 1
        nz.mov  pc, r0, ji_h
        out     r0, r0, INT2_CTL       # the second line: off, no handler, its vector to the ROM's handler
        lsto    r0, INT2_H
        lsto    r0, TXT_INV            # text not inverse
        lmov    r1, int2_handler
        lsto    r1, INT2_V
        # the screen in mode 0 (21/12/2026; opc7sys_screen.s's mode_set): its shape and pens; with the colour display, a
        # program's other mode, screens or scrolling undone, and the screen cleared if there were any
        PUSH    (r4)
        PUSH    (r5)
        PUSH    (r6)
        PUSH    (r7)
        PUSH    (r13)
        in      r4, r0, VID_MODE       # (0 without the colour display)
        in      r1, r0, VID_DSTART
        or      r4, r1
        in      r1, r0, VID_WSTART
        or      r4, r1
        PUSH    (r4)
        mov     r1, r0
        mov     r7, r0
        jsr     r6, r0, mode_dims
        jsr     r13, r0, mode_set
        POP     (r4)
        cmp     r4, r0
        nz.ljsr r13, txt_clear
        POP     (r13)
        POP     (r7)
        POP     (r6)
        POP     (r5)
        POP     (r4)
        mov     pc, r13

        # ---------------------------------------------------------------- interrupts
        # The interrupt controller (I/O 0x50) is on the CPU's int_b[0], whose vector (0x0002, in
        # opc7sys_loader.s) comes here. Source 1, timer 1, is the tick, counted in TICKS; source 4 the
        # keyboard, decoded by km_irq (opc7sys_km.s); a source with
        # a program's handler (KL SET INTERRUPT) goes to it; any other is masked off. Uses r1 (and r2-r4,
        # r13 for a handler), on the stack; the CPU saves the PC and the flags.
int_handler:
        PUSH    (r1)
ih_next:
        in      r1, r0, INT_WHICH      # the highest priority source wanting service
        cmp     r1, r0, -1
        z.mov   pc, r0, ih_done
        cmp     r1, r0, 1              # timer 1
        nz.mov  pc, r0, ih_other
        mov     r1, r0, 2              # clear its event
        out     r1, r0, INT_PEND
        lld     r1, TICKS
        mov     r1, r1, 1
        lsto    r1, TICKS
        mov     pc, r0, ih_next
ih_other:
        PUSH    (r2)
        PUSH    (r3)
        PUSH    (r4)
        PUSH    (r13)
        cmp     r1, r0, 4              # the keyboard
        nz.mov  pc, r0, ih_prog
        jsr     r13, r0, km_irq        # (r1-r4)
        mov     pc, r0, ih_back
ih_prog:
        lmov    r2, INT_H
        add     r2, r1
        ld      r2, r2                 # its handler
        z.mov   pc, r0, ih_none
        jsr     r13, r2                # with r1 the source
        mov     pc, r0, ih_back
ih_none:
        jsr     r13, r0, int_mask_of   # no handler: masked off
        out     r1, r0, INT_MASK
ih_back:
        POP     (r13)
        POP     (r4)
        POP     (r3)
        POP     (r2)
        mov     pc, r0, ih_next
ih_done:
        POP     (r1)
        rti     pc, pc

        # int2_handler (14/12/2026): the CPU's second interrupt line (int_b[1], vector 0x0004, through
        # INT2_V, which a program may point at a handler of its own: it must keep every register and end
        # rti pc, pc). Calls the program's handler for source 8 (INT2_H, set by KL SET INTERRUPT) with r1
        # 8, as int_handler calls the controller's; without one, the line is disabled (INT2_CTL), as a
        # source without a handler is masked off.
int2_handler:
        PUSH    (r1)
        PUSH    (r2)
        PUSH    (r3)
        PUSH    (r4)
        PUSH    (r13)
        mov     r1, r0, 8
        lld     r2, INT2_H
        cmp     r2, r0
        z.mov   pc, r0, i2_none
        jsr     r13, r2
        mov     pc, r0, i2_back
i2_none:
        out     r0, r0, INT2_CTL
i2_back:
        POP     (r13)
        POP     (r4)
        POP     (r3)
        POP     (r2)
        POP     (r1)
        rti     pc, pc

        # ---------------------------------------------------------------- BCPL
        # jb_bcpl, at JB_BCPL: sys(Sys_ext, JB_BCPL, slot, a1, a2, a3, a4, a5) calls slot with a1-a5 in
        # r1-r5 (the syslib's Sys_ext gives r1 the slot and r2 a pointer to the rest); its r1 is sys()'s
        # result, and its r2 and r3 are left in JB_R2 and JB_R3. (A call with one argument, or none, can
        # be sys(Sys_ext, slot, a1) directly.)
jb_bcpl:
        mov     r6, r1
        ld      r5, r2, 4
        ld      r4, r2, 3
        ld      r3, r2, 2
        ld      r1, r2
        ld      r2, r2, 1
        PUSH    (r13)
        jsr     r13, r6
        lsto    r2, JB_R2
        lsto    r3, JB_R3
        POP     (r13)
        mov     pc, r13
