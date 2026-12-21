        # opc7sys_defs.s - the OPC7 system's I/O ports and system space (28/11/2026), for the boot ROM and
        # for programs (sysrun.sh assembles both with this and opc7sys_slots.s, the jump block's calls).
        # Memory (word addresses):
        #   0xFFE00-0xFFFFF  the system space (0xFFF00 up until 21/12/2026): the jump block's vectors at
        #                    0xFFE00-0xFFE7F, more variables from 0xFFE80, variables at 0xFFF00-0xFFF3F,
        #                    0xFFF40-0xFFF7F unused (the vectors until 21/12/2026: an older CLI.BIN still saves
        #                    and restores them), the loader's stack from 0xFFFFF down
        #   0xFFDFF down     a program's stack (r14 at the loader's g; 0xFFEFF until 21/12/2026)
        #   0x02000 up       the program and its data (0x01000 until 05/12/2026)
        #   0x00000-0x01FFF  instructions: the boot ROM (8K words; 4K until 05/12/2026), code only: reset and
        #                    the interrupt vectors at 0-5, the loader at 0x0200, the jump block at 0x0800
        #                    (../doc/jumpblock.md), the routines from 0x0A00 (opc7sys_rom.s, opc7sys_screen.s)
        #   0x00000-0x01FFF  data (14/12/2026): RAM, reserved for the system. The loader copies the table ROM
        #                    (I/O IOROM, IOROM_WORDS) there at reset: the font at FONT (0), then the keyboard's
        #                    tables, the loader's strings and the jump block's defaults. The tables are
        #                    assembled at TBL (sysimg.py takes them out into the table ROM's image), so their
        #                    RAM addresses are label - TBL.

        # I/O
        EQU     UART_ST, 0x00          # read: bit 0 room in the TX FIFO, bit 1 data in the RX FIFO; write: empty both
        EQU     UART_DATA, 0x01
        EQU     CACHE_CTL, 0x30        # write: bit 0 invalidates the instruction cache, bit 1 the data cache
        EQU     RESET_ST, 0x31         # read: bit 0 set if the last reset was a break on the UART (not power-on or S1)
        EQU     MEM_PROT, 0x32         # bit 0 WP: data stores to 0x0000-0x1FFF (the tables) ignored; bit 1 one was
                                       # (sticky: write 1 to clear); both 0 at reset (14/12/2026)
        EQU     INT2_CTL, 0x33         # the CPU's second interrupt line: bit 0 enabled; read bit 1 wanted (14/12/2026)
        EQU     VID_CTL, 0x40          # the display's control register (0 without one)
        EQU     VID_CUR, 0x41          # its text cursor, col + 256 * row
        EQU     VID_MODE, 0x42         # the ULX3S's colour display (opc7_video_col.v, 21/12/2026): its mode
        EQU     VID_DRAW, 0x43         # what a write to the window does: pen, paper << 8, kind << 16, action << 20
        EQU     VID_DSTART, 0x44       # the display start and
        EQU     VID_WSTART, 0x47       # the drawing start, in eights of pixels
        EQU     VID_BORDER, 0x45       # the border, 0xRGB
        EQU     VID_CAP, 0x46          # read: the frame's KB << 16 | its modes; 0 without the colour display
        EQU     VID_FLASH, 0x48        # the frames of an ink's first colour, and << 8 its second
        EQU     VID_INK, 0xA0          # 16 inks' first colours, 0xRGB, and
        EQU     VID_INK2, 0xB0         # their second
        EQU     VID_WIN, -0x8000       # the window, 0x8000 up: eight pixels a port (as an offset: out r, port, VID_WIN)
        EQU     INT_PEND, 0x50         # the interrupt controller: events (write 1s to clear them)
        EQU     INT_MASK, 0x51
        EQU     INT_WHICH, 0x52        # the source to serve (-1: none)
        EQU     TIM_CYCLES, 0x60       # the timers: cycles since reset
        EQU     TIM_CLOCK, 0x61        # the clock in kHz
        EQU     TIM1_PERIOD, 0x64
        EQU     TIM1_CTL, 0x66
        EQU     TIM2_PERIOD, 0x68
        EQU     TIM2_COUNT, 0x69
        EQU     TIM2_CTL, 0x6A
        EQU     PS2_ST, 0x70           # the PS/2 receiver (opc7_ps2.v): bit 0 a byte waiting, 1 a bad frame, 2 a byte lost
        EQU     PS2_DATA, 0x71         # read: pop a byte
        EQU     SPI_DATA, 0x80         # the SD card's SPI master (opc7_spi.v): a byte out and in
        EQU     SPI_CTL, 0x81          # bit 0 busy, bit 1 chip select, bits 15-8 the clock divider
        EQU     MDC_A, 0x90            # the multiply and divide co-processor (opc7_mdc.v, 20/12/2026): A
        EQU     MDC_MULU, 0x91         # write B: {HI, LO} := A * B, unsigned (0x92 signed)
        EQU     MDC_MULS, 0x92
        EQU     MDC_DIVU64, 0x93       # write D: LO, HI := {HI, LO} / D, {HI, LO} MOD D, unsigned (0x94 signed)
        EQU     MDC_DIVS64, 0x94
        EQU     MDC_DIVU, 0x95         # write D: LO, HI := A / D, A MOD D, unsigned (0x96 signed)
        EQU     MDC_DIVS, 0x96
        EQU     MDC_LO, 0x98           # LO and HI: a read waits until the result is ready
        EQU     MDC_HI, 0x99
        EQU     MDC_CLZ, 0x9A          # read: A's leading zeros
        EQU     MDC_ST, 0x9F           # read: 0x4D44 in bits 31-16, bit 1 the last divide failed, bit 0 busy
        EQU     IOROM, 0x2000          # the table ROM (read only), IOROM_WORDS words, copied to RAM from 0 at reset
        EQU     IOROM_WORDS, 0x400

        # the system space
        EQU     CON_ON, 0xFFF00        # 1 if the loader's own output goes to the screen too
        EQU     TICKS, 0xFFF01         # milliseconds since reset (the 1 kHz tick; wraps after 49 days)
        EQU     SCR_FLAG, 0xFFF02      # 1 if there is a display (found at reset)
        EQU     CON_OUT, 0xFFF03       # CON WRCH's outputs: bit 0 the UART, bit 1 the screen
        EQU     JB_R2, 0xFFF04         # JB_BCPL's copies of a call's r2 and r3, for BCPL
        EQU     JB_R3, 0xFFF05
        EQU     SD_STATE, 0xFFF07      # the SD card: 0 not ready, else bit 0 ready, 1 SDHC, 2 version 2 (opc7sys_sd.s)
        EQU     CLI_RUN, 0xFFF06       # not 0 while a CLI runs a program: its end returns (__plat_exit) instead of halting
        EQU     INT_H, 0xFFF08         # 8 words: a program's handler for each interrupt source (0: none)
        EQU     KM_BUF, 0xFFF10        # 16 words: the keyboard's characters, a ring (opc7sys_km.s)
        EQU     KM_HEAD, 0xFFF20       # where km_irq puts the next
        EQU     KM_TAIL, 0xFFF21       # where KM READ CHAR takes the next (= KM_HEAD: empty)
        EQU     KM_STATE, 0xFFF22      # the decoder's prefixes
        EQU     KM_MODS, 0xFFF23       # Shift, Ctrl, Alt (left, right) and Caps Lock (KMOD_ in opc7sys_km.s)
        EQU     KM_ESC, 0xFFF24        # 1 if Esc was pressed (KM TEST ESCAPE clears it)
        EQU     CLI_CWD, 0xFFF25       # while CLI_RUN: the CLI's current directory, a BCPL string's word address
        EQU     CLI_LINE, 0xFFF26      # and the command's line (cli.b sets them; the ROM doesn't use them)
        EQU     SCR_MODE, 0xFFF27      # the screen mode (SCR SET MODE; only 0 here: 512 x 256, 1 bit a pixel)
        EQU     GRA_COL, 0xFFF28       # the graphics pen: its colour (GRA SET PEN)
        EQU     GRA_ACT, 0xFFF29       # and its action: 0 store, 1 OR, 2 AND, 3 EOR, 4 invert, else none
        EQU     GRA_OP, 0xFFF2A        # what the pen does to a pixel here: 0 clear, 1 set, 2 invert, 5 nothing
        EQU     INT2_V, 0xFFF2B        # the second interrupt line's vector (0x0004 jumps through it): int2_handler
        EQU     INT2_H, 0xFFF2C        # and a program's handler for it, source 8 (0: none) (14/12/2026)
        EQU     KM_KEYS, 0xFFF2D       # 8 words: the keys held, a bit a key number (KM TEST KEY, 14/12/2026)
        EQU     TXT_INV, 0xFFF35       # text's background: 0, or all ones: inverse (TXT SET INVERSE, 16/12/2026)
        EQU     JV, 0xFFE00            # the jump block's vectors (128; at 0xFFF40, 64, until 21/12/2026)
        # the screen's shape and the colour display's state (21/12/2026; opc7sys_colour.s)
        EQU     SCR_COL, 0xFFE80       # 1 if the colour routines are in use (the colour display, any mode)
        EQU     SCR_COLS, 0xFFE81      # the mode's text columns (its width / 8)
        EQU     SCR_ROWS, 0xFFE82      # its text rows
        EQU     SCR_H, 0xFFE83         # its height in pixels
        EQU     SCR_BPP, 0xFFE84       # its bits a pixel
        EQU     TXT_PEN, 0xFFE85       # text's ink and
        EQU     TXT_PAPER, 0xFFE86     # its background's (TXT SET PEN, SET PAPER)
        EQU     SCR_TOP, 0xFFE87       # how far the text has scrolled, in eights of pixels (added to both starts)
        EQU     SCR_SHOWN, 0xFFE88     # the screen shown and
        EQU     SCR_DRAWN, 0xFFE89     # the screen drawn (SCR SET SCREENS)
        EQU     PROG_START, 0x02000
        EQU     TBL, 0xF0000           # where the tables are assembled (in no memory: see above)
        EQU     FONT, 0x00000          # the font in RAM: two words a character (opc7sys_font.s)
        EQU     SYS_STACK, 0xFFFFF
        EQU     PROG_STACK, 0xFFDFF
        EQU     KL_VERSION_NO, 0x0100  # KL VERSION's r1: the jump block's version, 1.0
        EQU     PLATFORM_ID, 0x0700    # and its r2: sys(Sys_platform)
