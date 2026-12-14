        # opc7sys_km.s - the PS/2 keyboard (30/11/2026): the jump block's KM calls and km_irq, which the
        # interrupt handler (opc7sys_rom.s) calls for source 4, the receiver (opc7_ps2.v, I/O 0x70). It
        # decodes scan code set 2 into characters (the tables: opc7sys_keys.s, mkkeys.py) and puts them
        # in KM_BUF, a 16 entry ring in the system space (one fewer kept: head = tail is empty). Assembled
        # after opc7sys_screen.s, where it continues.
        #
        # The decoding: F0 (a release) and E0 (an extended key) prefix the next code; E1, Pause's own
        # sequence, skips its 7 bytes. Shift, Ctrl and Alt, left and right, set and clear their bits in
        # KM_MODS as they are pressed and released; Caps Lock toggles one. A key's press then gives its
        # character: shifted with Shift (letters: Shift or Caps Lock, not both), and with Ctrl, 0x40-0x7F
        # becomes 0x00-0x1F (Ctrl+C is 3). Releases, unknown codes and the keyboard's own replies (0xAA
        # at power on, 0xFA...) give nothing. Esc sets KM_ESC as well (KM TEST ESCAPE). A full buffer
        # drops the key. Typematic repeats are more presses, so more characters.

        EQU     KMOD_LSHIFT, 1
        EQU     KMOD_RSHIFT, 2
        EQU     KMOD_LCTRL, 4
        EQU     KMOD_RCTRL, 8
        EQU     KMOD_LALT, 16
        EQU     KMOD_RALT, 32
        EQU     KMOD_CAPS, 64

        # ---------------------------------------------------------------- the calls
km_read_char:                          # r1 a character, C set; none: r1 -1, C clear; uses r2 only (CON's)
        lld     r1, KM_TAIL
        lld     r2, KM_HEAD
        cmp     r1, r2
        z.mov   pc, r0, kr_none
        lmov    r2, KM_BUF
        add     r2, r1
        ld      r2, r2                 # the character
        add     r1, r0, 1
        and     r1, r0, 15
        lsto    r1, KM_TAIL
        mov     r1, r2
        SEC     ()
        mov     pc, r13
kr_none:
        mov     r1, r0, -1
        CLC     ()
        mov     pc, r13
km_wait_char:                          # r1 the next character, waiting for one; uses r2 only
        PUSH    (r13)
kw_l:   jsr     r13, r0, km_read_char
        nc.mov  pc, r0, kw_l
        POP     (r13)
        mov     pc, r13
km_test_escape:                        # r1 1 and C set if Esc was pressed since the last call, else 0, C clear
        getpsr  r2, psr                # (interrupts off: the flag's read and clear are one)
        putpsr  psr, r0
        lld     r1, KM_ESC
        lsto    r0, KM_ESC
        putpsr  psr, r2
        cmp     r1, r0, 1              # C set if r1 >= 1
        mov     pc, r13
km_get_shift:                          # r1 bits: 1 Shift, 2 Ctrl, 4 Alt (either side), 8 Caps Lock
        lld     r2, KM_MODS
        mov     r1, r0
        mov     r3, r2
        and     r3, r0, KMOD_LSHIFT + KMOD_RSHIFT
        nz.or   r1, r0, 1
        mov     r3, r2
        and     r3, r0, KMOD_LCTRL + KMOD_RCTRL
        nz.or   r1, r0, 2
        mov     r3, r2
        and     r3, r0, KMOD_LALT + KMOD_RALT
        nz.or   r1, r0, 4
        and     r2, r0, KMOD_CAPS
        nz.or   r1, r0, 8
        mov     pc, r13
km_flush:                              # the buffer emptied
        lld     r1, KM_HEAD
        lsto    r1, KM_TAIL
        mov     pc, r13

        # KM TEST KEY (14/12/2026): r1 a key number (0-255): its PS/2 set 2 scan code, 0x80 + the code
        # for an extended (E0) key; r1 := 1 if it is held down, else 0, C set (not a key number: r1 0, C
        # clear). From KM_KEYS, which km_irq keeps from the keys' make and break codes. Uses r2, r3.
km_test_key:
        cmp     r1, r0, 256
        c.mov   pc, r0, tk_no
        PUSH    (r13)
        jsr     r13, r0, km_bit        # r2 the word's address, r3 the key's bit
        POP     (r13)
        ld      r1, r2
        and     r1, r3
        nz.mov  r1, r0, 1
        SEC     ()
        mov     pc, r13
tk_no:  mov     r1, r0
        CLC     ()
        mov     pc, r13

        # km_bit (link r13): r1 a key number (0-255); r2 := its word in KM_KEYS, r3 := its bit. Keeps r1.
km_bit: mov     r2, r1
        and     r2, r0, 31
        mov     r3, r0, 1
kb_l:   cmp     r2, r0
        z.mov   pc, r0, kb_d
        add     r3, r3
        sub     r2, r0, 1
        mov     pc, r0, kb_l
kb_d:   mov     r2, r1
        lsr     r2, r2
        lsr     r2, r2
        lsr     r2, r2
        lsr     r2, r2
        lsr     r2, r2
        and     r2, r0, 7
        PUSH    (r1)
        lmov    r1, KM_KEYS
        add     r2, r1
        POP     (r1)
        mov     pc, r13

        # km_init (link r13), from jb_init: the buffer and decoder empty, no modifiers, the receiver's
        # FIFO and errors cleared. Uses r1.
km_init:
        lsto    r0, KM_HEAD
        lsto    r0, KM_TAIL
        lsto    r0, KM_STATE
        lsto    r0, KM_MODS
        lsto    r0, KM_ESC
        lmov    r1, KM_KEYS            # no keys held
        sto     r0, r1
        sto     r0, r1, 1
        sto     r0, r1, 2
        sto     r0, r1, 3
        sto     r0, r1, 4
        sto     r0, r1, 5
        sto     r0, r1, 6
        sto     r0, r1, 7
        mov     r1, r0, 0x0E           # empty the FIFO, clear the errors
        out     r1, r0, PS2_ST
        mov     pc, r13

        # ---------------------------------------------------------------- km_irq
        # km_irq (link r13), from the interrupt handler with interrupts off: every byte the receiver has,
        # decoded. Uses r1-r4 (the handler saves them).
km_irq:
kq_next:
        in      r1, r0, PS2_ST
        and     r1, r0, 1
        z.mov   pc, r13                # no more bytes
        in      r1, r0, PS2_DATA       # r1 the byte
        lld     r2, KM_STATE           # r2: bit 0 a release, bit 1 extended, bits 11-8 bytes to skip
        mov     r3, r2
        and     r3, r0, 0x0F00
        z.mov   pc, r0, kq_pre
        sub     r2, r0, 0x0100         # skipping (Pause)
        lsto    r2, KM_STATE
        mov     pc, r0, kq_next
kq_pre: cmp     r1, r0, 0xF0
        nz.mov  pc, r0, kq_e0
        or      r2, r0, 1
        lsto    r2, KM_STATE
        mov     pc, r0, kq_next
kq_e0:  cmp     r1, r0, 0xE0
        nz.mov  pc, r0, kq_e1
        or      r2, r0, 2
        lsto    r2, KM_STATE
        mov     pc, r0, kq_next
kq_e1:  cmp     r1, r0, 0xE1
        nz.mov  pc, r0, kq_code
        mov     r2, r0, 0x0700         # skip the rest of Pause's 8 bytes
        lsto    r2, KM_STATE
        mov     pc, r0, kq_next

        # a code, with its prefixes in r2 (now used up)
kq_code:
        lsto    r0, KM_STATE
        PUSH    (r1)                   # the keys held (KM_KEYS, 14/12/2026): the key number's bit set by a
        PUSH    (r2)                   # make code, cleared by a break code
        PUSH    (r13)
        mov     r4, r2                 # r4: the prefixes
        and     r1, r0, 0xFF
        mov     r3, r4
        and     r3, r0, 2
        nz.or   r1, r0, 0x80           # an extended key: 0x80 + its code
        jsr     r13, r0, km_bit
        ld      r1, r2
        and     r4, r0, 1
        nz.mov  pc, r0, kq_kup
        or      r1, r3                 # pressed
        mov     pc, r0, kq_kst
kq_kup: not     r3, r3                 # released
        and     r1, r3
kq_kst: sto     r1, r2
        POP     (r13)
        POP     (r2)
        POP     (r1)
        mov     r3, r0                 # r3: the modifier bit, if it is one
        cmp     r1, r0, 0x14
        z.mov   r3, r0, KMOD_LCTRL
        cmp     r1, r0, 0x11
        z.mov   r3, r0, KMOD_LALT
        mov     r4, r2
        and     r4, r0, 2
        nz.mov  pc, r0, kq_mext
        cmp     r1, r0, 0x12
        z.mov   r3, r0, KMOD_LSHIFT
        cmp     r1, r0, 0x59
        z.mov   r3, r0, KMOD_RSHIFT
        mov     pc, r0, kq_mod
kq_mext:
        cmp     r1, r0, 0x12           # E0 12 and E0 59: the "fake shifts" of some extended keys
        z.mov   pc, r0, kq_next
        cmp     r1, r0, 0x59
        z.mov   pc, r0, kq_next
        add     r3, r3                 # E0 14, E0 11: the right Ctrl and Alt
kq_mod: cmp     r3, r0
        z.mov   pc, r0, kq_key
        lld     r4, KM_MODS
        and     r2, r0, 1
        nz.mov  pc, r0, kq_mup
        or      r4, r3                 # pressed
        lsto    r4, KM_MODS
        mov     pc, r0, kq_next
kq_mup: not     r3, r3                 # released
        and     r4, r3
        lsto    r4, KM_MODS
        mov     pc, r0, kq_next

        # a key that isn't a modifier: nothing for its release
kq_key: mov     r4, r2
        and     r4, r0, 1
        nz.mov  pc, r0, kq_next
        mov     r4, r2
        and     r4, r0, 2
        nz.mov  pc, r0, kq_ext
        cmp     r1, r0, 0x58           # Caps Lock
        nz.mov  pc, r0, kq_f7
        lld     r4, KM_MODS
        xor     r4, r0, KMOD_CAPS
        lsto    r4, KM_MODS
        mov     pc, r0, kq_next
kq_f7:  cmp     r1, r0, 0x83           # F7, beyond the table
        nz.mov  pc, r0, kq_tab
        mov     r3, r0, 0x97
        mov     pc, r0, kq_put
kq_tab: cmp     r1, r0, 0x80
        c.mov   pc, r0, kq_next        # 0x80 up: not a key (0xAA, 0xFA... replies)
        ld      r3, r1, km_table - TBL # r3: the character | the shifted one << 8 (the table in RAM)
        mov     r4, r3
        and     r4, r0, 0xFF
        z.mov   pc, r0, kq_next        # no character
        lld     r2, KM_MODS
        mov     r1, r2                 # r1: 1 if shifted
        and     r1, r0, KMOD_LSHIFT + KMOD_RSHIFT
        nz.mov  r1, r0, 1
        sub     r4, r0, 0x61           # a letter (a-z): Caps Lock flips the shift
        cmp     r4, r0, 26
        c.mov   pc, r0, kq_sh
        mov     r4, r2
        and     r4, r0, KMOD_CAPS
        nz.xor  r1, r0, 1
kq_sh:  cmp     r1, r0
        nz.bperm r3, r3, 0x4441        # the shifted character (bperm leaves z clear: the and is skipped)
        z.and   r3, r0, 0xFF           # or the plain one
        mov     r4, r2                 # Ctrl: 0x40-0x7F to 0x00-0x1F
        and     r4, r0, KMOD_LCTRL + KMOD_RCTRL
        z.mov   pc, r0, kq_put
        cmp     r3, r0, 0x40
        nc.mov  pc, r0, kq_put
        cmp     r3, r0, 0x80
        c.mov   pc, r0, kq_put
        and     r3, r0, 0x1F

        # r3 a character for the buffer
kq_put: cmp     r3, r0, 27
        nz.mov  pc, r0, kq_buf
        mov     r4, r0, 1
        lsto    r4, KM_ESC
kq_buf: lld     r1, KM_HEAD
        mov     r2, r1
        add     r2, r0, 1
        and     r2, r0, 15
        lld     r4, KM_TAIL
        cmp     r2, r4
        z.mov   pc, r0, kq_next        # full: dropped
        lmov    r4, KM_BUF
        add     r4, r1
        sto     r3, r4
        lsto    r2, KM_HEAD
        mov     pc, r0, kq_next

        # an E0 key: its character from km_ext
kq_ext: mov     r2, r0
ke_l:   ld      r3, r2, km_ext - TBL
        z.mov   pc, r0, kq_next        # not there
        bperm   r4, r3, 0x4441
        cmp     r4, r1
        nz.mov  pc, r0, ke_n
        and     r3, r0, 0xFF
        mov     pc, r0, kq_put
ke_n:   add     r2, r0, 1
        mov     pc, r0, ke_l

        # the tables (mkkeys.py)
