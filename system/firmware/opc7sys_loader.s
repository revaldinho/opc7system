        # opc7sys_loader.s - the boot loader in the OPC7 system's boot ROM (opc7hsys.v), assembled with
        # the firmware (opc7sys_rom.s and the rest: see sysrun.sh) into the ROM image. At reset it
        # prints a banner and a prompt and obeys commands from the UART, one a line; every character
        # is echoed, CR or LF ends a line, and an error prints '?' before the next prompt:
        #
        #   :AAAAANNW...WCCCCCCCC  a record: 5 hex digits of word address, 2 of word count (00-FF),
        #                          the words (8 hex digits each), and a checksum such that address +
        #                          count + words + checksum = 0 (mod 2**32). The words are stored as
        #                          they arrive, so a record that fails is sent again.
        #   g [addr]               run from addr (default PROG_START, 0x02000), with r14 (the stack) 0xFFEFF, after
        #                          invalidating the caches
        #   r addr [n]             print n words (default 1) from addr, one a line
        #   z addr n               zero n words from addr
        #   c addr n               print the sum of n words from addr (mod 2**32)
        #   ?                      list the commands
        #
        # Stores below 0x02000 (: and z) are ignored: the tables' RAM is write protected (MEM_PROT, 14/12/2026).
        # Numbers are hex. Programs start at 0x02000 (sial2opc.py --codestart 0x2000, as sysrun.sh builds); the host
        # (sysload.py) zeroes the program's range first, since its image leaves out blocks of zeros.
        # With a display (opc7_video.v; read back from its control register) it is also the loader's screen:
        # cleared at reset, the cursor shown, and everything the loader prints or echoes goes to it as
        # well as to the UART, except records (they would fill it). Programs' output goes only where they
        # send it (CON WRCH: the UART and the screen, as the boot's; the UART alone before 22/12/2026).
        # The loader's stack and variables are in the system's space, the top 256 words of memory
        # (0xFFF00-0xFFFFF), and a program's stack starts below that. Registers: r1 character, r2 scratch,
        # r3 string (and gethex's scratch), r4 value, r5 digit count, r6 address, r7 count, r8 sum, r9 error
        # flag; r13 links putc and hexval, r12 getc, r11 the other subroutines, r10 range.

        # (The I/O ports and the system space are in opc7sys_defs.s.)

        ORG     0x0000
        lmov    pc, loader             # reset
        ORG     0x0002
        lmov    pc, int_handler        # int_b[0]: the interrupt controller (opc7sys_rom.s)
        ORG     0x0004
        lld     pc, INT2_V             # int_b[1]: through its vector in RAM, int2_handler (opc7sys_rom.s)

        ORG     0x0200
loader:
        lmov    r14, SYS_STACK
        ljsr    r13, sys_init          # the 1 kHz tick, interrupts on (opc7sys_rom.s)
        jsr     r13, r0, con_on
        cmp     r2, r0
        z.mov   pc, r0, no_screen
        mov     r1, r0, 0x0073         # the display on, the cursor too, white on black
        out     r1, r0, VID_CTL
        ljsr    r13, txt_clear         # clear it (directly: see putc)
no_screen:
        mov     r3, r0, s_banner - TBL
        jsr     r11, r0, puts
        jsr     r13, r0, boot          # CLI.BIN from the SD card, unless the reset was a break (opc7sys_boot.s)
        cmp     r3, r0                 # here if not: why, or nothing after a break
        nz.jsr  r11, r0, puts
prompt:
        mov     r3, r0, s_prompt - TBL
        jsr     r11, r0, puts
command:
        jsr     r12, r0, getr          # the command, echoed after deciding about the screen
        cmp     r1, r0, 58             # ':': records are not shown there, nor the prompts between them
        z.lsto  r0, CON_ON
        nz.jsr  r13, r0, con_on
        jsr     r12, r0, echo
        cmp     r1, r0, 13
        z.mov   pc, r0, prompt         # an empty line
        cmp     r1, r0, 10
        z.mov   pc, r0, prompt
        cmp     r1, r0, 58             # ':'
        z.mov   pc, r0, record
        cmp     r1, r0, 63             # '?'
        z.mov   pc, r0, help
        or      r1, r0, 0x20           # letters in lower case
        cmp     r1, r0, 103            # 'g'
        z.mov   pc, r0, go
        cmp     r1, r0, 114            # 'r'
        z.mov   pc, r0, readw
        cmp     r1, r0, 122            # 'z'
        z.mov   pc, r0, zero
        cmp     r1, r0, 99             # 'c'
        z.mov   pc, r0, csum
        mov     pc, r0, bad

        # an error: the rest of the line is ignored (unless the bad character ended it), then '?'
bad:
        cmp     r1, r0, 13
        z.mov   pc, r0, bad_end
        cmp     r1, r0, 10
        z.mov   pc, r0, bad_end
        jsr     r12, r0, getc
        mov     pc, r0, bad
bad_end:
        jsr     r13, r0, con_on
        mov     r3, r0, s_error - TBL
        jsr     r11, r0, puts
        mov     pc, r0, prompt

        # :AAAAANNW...WCCCCCCCC
record:
        mov     r5, r0, 5
        jsr     r11, r0, gethexn
        cmp     r9, r0
        nz.mov  pc, r0, bad
        mov     r6, r4                 # address
        mov     r8, r4                 # the sum
        mov     r5, r0, 2
        jsr     r11, r0, gethexn
        cmp     r9, r0
        nz.mov  pc, r0, bad
        mov     r7, r4                 # count
        add     r8, r4
        cmp     r7, r0
        z.mov   pc, r0, rec_sum
rec_word:
        mov     r5, r0, 8
        jsr     r11, r0, gethexn
        cmp     r9, r0
        nz.mov  pc, r0, bad
        sto     r4, r6
        add     r8, r4
        add     r6, r0, 1
        sub     r7, r0, 1
        nz.mov  pc, r0, rec_word
rec_sum:
        mov     r5, r0, 8
        jsr     r11, r0, gethexn
        cmp     r9, r0
        nz.mov  pc, r0, bad
        add     r8, r4
        jsr     r12, r0, getc          # the end of the line
        jsr     r11, r0, eol
        cmp     r9, r0
        nz.mov  pc, r0, bad
        cmp     r8, r0
        nz.mov  pc, r0, bad_end        # checksum
        mov     pc, r0, prompt

        # g [addr]
go:
        jsr     r11, r0, gethex
        jsr     r11, r0, eol
        cmp     r9, r0
        nz.mov  pc, r0, bad
        cmp     r5, r0
        z.lmov  r4, PROG_START
        lmov    r14, PROG_STACK        # the stack, below the system's space
        mov     r2, r0, 3              # invalidate both caches (0x30): the instruction cache holds
        out     r2, r0, 0x30           # nothing of the code just loaded (ignored without caches)
        ljsr    r13, jb_init           # the jump block's vectors, CON WRCH and interrupts as at reset (r1-r3)
        mov     pc, r4

        # r addr [n]
readw:
        jsr     r11, r0, gethex
        cmp     r5, r0
        z.mov   pc, r0, bad            # an address is needed
        mov     r6, r4
        jsr     r11, r0, gethex
        jsr     r11, r0, eol
        cmp     r9, r0
        nz.mov  pc, r0, bad
        mov     r7, r4
        cmp     r5, r0
        z.mov   r7, r0, 1
rd_word:
        mov     r4, r6
        mov     r5, r0, 5
        jsr     r11, r0, puthex
        mov     r1, r0, 32             # ' '
        jsr     r13, r0, putc
        ld      r4, r6
        mov     r5, r0, 8
        jsr     r11, r0, puthex
        mov     r3, r0, s_crlf - TBL
        jsr     r11, r0, puts
        add     r6, r0, 1
        sub     r7, r0, 1
        nz.mov  pc, r0, rd_word
        mov     pc, r0, prompt

        # z addr n, c addr n: r6 the address, r7 the count (both needed)
range:                                 # (link r10: gethex and eol use r11)
        jsr     r11, r0, gethex
        cmp     r5, r0
        z.mov   pc, r0, bad
        mov     r6, r4
        jsr     r11, r0, gethex
        cmp     r5, r0
        z.mov   pc, r0, bad
        mov     r7, r4
        jsr     r11, r0, eol
        cmp     r9, r0
        nz.mov  pc, r0, bad
        mov     pc, r10
zero:                                   # (22/12/2026: eight words a pass, the n MOD 8 others first)
        jsr     r10, r0, range
        mov     r8, r7
        and     r8, r0, 7
        z.mov   pc, r0, zr_eights
zr_word:
        sto     r0, r6
        add     r6, r0, 1
        sub     r8, r0, 1
        nz.mov  pc, r0, zr_word
zr_eights:
        lsr     r7, r7
        lsr     r7, r7
        lsr     r7, r7
        cmp     r7, r0
        z.mov   pc, r0, prompt
zr_eight:
        sto     r0, r6
        sto     r0, r6, 1
        sto     r0, r6, 2
        sto     r0, r6, 3
        sto     r0, r6, 4
        sto     r0, r6, 5
        sto     r0, r6, 6
        sto     r0, r6, 7
        add     r6, r0, 8
        sub     r7, r0, 1
        nz.mov  pc, r0, zr_eight
        mov     pc, r0, prompt
csum:
        jsr     r10, r0, range
        mov     r8, r0
        cmp     r7, r0
        z.mov   pc, r0, cs_print
cs_word:
        ld      r4, r6
        add     r8, r4
        add     r6, r0, 1
        sub     r7, r0, 1
        nz.mov  pc, r0, cs_word
cs_print:
        mov     r4, r8
        mov     r5, r0, 8
        jsr     r11, r0, puthex
        mov     r3, r0, s_crlf - TBL
        jsr     r11, r0, puts
        mov     pc, r0, prompt

help:
        jsr     r12, r0, getc
        jsr     r11, r0, eol
        cmp     r9, r0
        nz.mov  pc, r0, bad
        mov     r3, r0, s_help - TBL
        jsr     r11, r0, puts
        mov     pc, r0, prompt

        # ------------------------------------------------------------------
        # getc (link r12): r1 := the next character, echoed (CR and LF as CR LF); uses r2, r3
getc:
        in      r1, r0, UART_ST
        and     r1, r0, 0x02
        z.mov   pc, r0, getc
        in      r1, r0, UART_DATA
echo:                                  # (link r12) echo r1 as getc does
        cmp     r1, r0, 13
        z.mov   pc, r0, getc_eol
        cmp     r1, r0, 10
        z.mov   pc, r0, getc_eol
        jsr     r13, r0, putc
        mov     pc, r12
getc_eol:
        mov     r3, r1                 # keep the character (putc uses r2)
        mov     r1, r0, 13
        jsr     r13, r0, putc
        mov     r1, r0, 10
        jsr     r13, r0, putc
        mov     r1, r3
        mov     pc, r12

        # getr (link r12): r1 := the next character, not echoed
getr:
        in      r1, r0, UART_ST
        and     r1, r0, 0x02
        z.mov   pc, r0, getr
        in      r1, r0, UART_DATA
        mov     pc, r12

        # con_on (link r13): the loader's output to the screen too, if there is one; r2 := CON_ON
con_on:
        in      r2, r0, VID_CTL
        and     r2, r0, 1              # (the display's on bit: 0 without a display)
        lsto    r2, CON_ON
        mov     pc, r13

        # putc (link r13): send r1, and show it on the screen if CON_ON; uses r2. The screen routine is
        # called by its label, not its jump block slot: the slot goes through a vector in RAM, which a
        # program or a z command can overwrite (30/11/2026), and the loader must work whatever RAM holds
putc:
        in      r2, r0, UART_ST
        and     r2, r0, 0x01
        z.mov   pc, r0, putc
        out     r1, r0, UART_DATA
        lld     r2, CON_ON
        cmp     r2, r0
        z.mov   pc, r13
        PUSH    (r13)
        PUSH    (r1)
        PUSH    (r3)
        PUSH    (r4)
        PUSH    (r5)
        PUSH    (r6)
        PUSH    (r7)
        ljsr    r13, txt_output_raw    # directly, not through TXT OUTPUT's vector: RAM can't break the loader
        POP     (r7)
        POP     (r6)
        POP     (r5)
        POP     (r4)
        POP     (r3)
        POP     (r1)
        POP     (r13)
        mov     pc, r13

        # puts (link r11): send the string at r3 (in RAM: label - TBL, opc7sys_strings.s), packed four
        # characters a word (the first in the low byte), ending with a zero word; zero bytes are skipped (a
        # line's padding). Uses r1, r2; r3 is left after the string
puts:
        PUSH    (r4)
pu_w:   ld      r4, r3
        add     r3, r0, 1
        cmp     r4, r0
        z.mov   pc, r0, pu_end
pu_c:   bperm   r1, r4, 0x4440         # the next character, in the low byte
        cmp     r1, r0
        nz.jsr  r13, r0, putc
        bperm   r4, r4, 0x4321         # the rest, a byte down
        cmp     r4, r0
        nz.mov  pc, r0, pu_c
        mov     pc, r0, pu_w
pu_end: POP     (r4)
        mov     pc, r11

        # eol (link r11): r9 := 0 if r1 ends the line (CR or LF), else 1
eol:
        mov     r9, r0
        cmp     r1, r0, 13
        z.mov   pc, r11
        cmp     r1, r0, 10
        z.mov   pc, r11
        mov     r9, r0, 1
        mov     pc, r11

        # hexval: r1 := the value of hex digit r1 (r9 := 1 if it is not one); inline helper, link r13
hexval:
        mov     r2, r1
        sub     r2, r0, 48             # '0'
        cmp     r2, r0, 10
        nc.mov  pc, r0, hv_ok          # 0-9
        mov     r2, r1
        or      r2, r0, 0x20
        sub     r2, r0, 97             # 'a'
        cmp     r2, r0, 6
        c.mov   pc, r0, hv_bad
        add     r2, r0, 10
hv_ok:
        mov     r1, r2
        mov     pc, r13
hv_bad:
        mov     r9, r0, 1
        mov     pc, r13

        # gethexn (link r11): r4 := the next r5 characters as hex (r9 := 1 at a character that is not
        # a hex digit, which is left in r1); uses r1, r2, r5
gethexn:
        mov     r4, r0
        mov     r9, r0
ghn_digit:
        jsr     r12, r0, getc
        jsr     r13, r0, hexval
        cmp     r9, r0
        nz.mov  pc, r11
        add     r4, r4
        add     r4, r4
        add     r4, r4
        add     r4, r4
        or      r4, r1
        sub     r5, r0, 1
        nz.mov  pc, r0, ghn_digit
        mov     pc, r11

        # gethex (link r11): skip spaces, then r4 := a hex number, r5 := its digits (0: none); r1 is
        # the character after it; uses r2, r3, r9
gethex:
        mov     r4, r0
        mov     r5, r0
gh_space:
        jsr     r12, r0, getc
        cmp     r1, r0, 32
        z.mov   pc, r0, gh_space
gh_digit:
        mov     r9, r0
        mov     r3, r1                 # hexval changes r1 and r2
        jsr     r13, r0, hexval
        cmp     r9, r0
        nz.mov  pc, r0, gh_end
        add     r4, r4
        add     r4, r4
        add     r4, r4
        add     r4, r4
        or      r4, r1
        add     r5, r0, 1
        jsr     r12, r0, getc
        mov     pc, r0, gh_digit
gh_end:
        mov     r1, r3                 # the character that ended the number
        mov     r9, r0
        mov     pc, r11

        # puthex (link r11): send the low r5 hex digits of r4; uses r1, r2, r4, r5, r9
puthex:
        mov     r9, r0, 8
        sub     r9, r5                 # shift the digits wanted to the top: 4 * (8 - r5) places
        z.mov   pc, r0, ph_digit
ph_align:
        add     r4, r4
        add     r4, r4
        add     r4, r4
        add     r4, r4
        sub     r9, r0, 1
        nz.mov  pc, r0, ph_align
ph_digit:
        mov     r1, r0
        add     r4, r4                 # the top bit to C, then into r1
        rol     r1, r1
        add     r4, r4
        rol     r1, r1
        add     r4, r4
        rol     r1, r1
        add     r4, r4
        rol     r1, r1
        add     r1, r0, 48             # '0'
        cmp     r1, r0, 58             # past '9': a letter
        c.add   r1, r0, 7              # 'A' - '9' - 1
        jsr     r13, r0, putc
        sub     r5, r0, 1
        nz.mov  pc, r0, ph_digit
        mov     pc, r11
