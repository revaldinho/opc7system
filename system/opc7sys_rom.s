        # opc7sys_rom.s - opc/bcpl/opc7_rom.s for the OPC7 system (opc7hsys.v): the same entry
        # points, with READCHAR and WRITECHAR on the system UART (I/O 0x00 status, 0x01 data).
        # Built with the program in phase 1: everything below 0x1000 becomes the boot ROM.
        #
        # Memory (word addresses; the boot ROM is the first 4096 words, opc7sys_loader.s has the details):
        #   0xFFF00-0xFFFFF  the system space: CON_ON at 0xFFF00, TICKS at 0xFFF01, the loader's stack down
        #                    from 0xFFFFF
        #   0xFFEFF down     a program's stack (r14 at the loader's g)
        #   0x01000 up       the program and its data
        #   0x00800-0x00FFF  free
        #   0x00600-0x007FF  the font (opc7sys_font.s)
        #   0x00400-0x005FF  the screen and I/O routines, their jump table at 0x0400 (opc7sys_screen.s)
        #   0x00200-0x003FF  the boot loader (opc7sys_loader.s)
        #   0x00100-0x001FF  READCHAR, WRITECHAR, OSNEWL's code, sys_init and the interrupt handler (here)
        #   0x000C8-0x000F4  the MOS entry points, at their BBC offsets from &FFC8 (here)
        #   0x00000          reset: to the loader; 0x0002 and 0x0004, the interrupt vectors, to int_handler
        #
        # READCHAR and WRITECHAR use the UART; OSWORD and OSBYTE only return.
        #

        ORG 0x0100
        # --------------------------------------------------------------
        #
        # READCHAR
        #
        # Read a single ascii character from the UART, waiting for one to arrive
        #
        # Entry:
        #       none
        # Exit:
        #       r1 is character read in
        #       r2 used as temporary
        # ---------------------------------------------------------------
READCHAR:
        in      r1, r0, 0x00           # UART status
        and     r1, r0, 0x02           # bit 1: a byte has arrived
        z.mov   pc, r0, READCHAR
        in      r1, r0, 0x01           # pop it
        RTS     ()
        # --------------------------------------------------------------
        #
        # WRITECHAR
        #
        # Output a single ascii character to the UART, waiting for room in its FIFO
        #
        # Entry:
        #       r1 is the character to output
        # Exit:
        #       r2 used as temporary
        # ---------------------------------------------------------------
WRITECHAR:
        in      r2, r0, 0x00           # UART status
        and     r2, r0, 0x01           # bit 0: room in the TX FIFO
        z.mov   pc, r0, WRITECHAR
        out     r1, r0, 0x01           # push the character
        RTS     ()
osnewl_code:
        PUSH    (r13)
        lmov    r1,0x0a
        JSR     (OSWRCH)
        lmov    r1,0x0d
        JSR     (OSWRCH)
        POP     (r13)
        RTS     ()

        # --------------------------------------------------------------
        #
        # Interrupts (26/11/2026). The interrupt controller (I/O 0x50) is on the CPU's int_b[0], whose
        # vector (0x0002, in opc7sys_loader.s) comes here; the timers are at I/O 0x60. sys_init, called
        # by the loader at reset, starts timer 1 at 1 kHz, lets its interrupt (source 1) through and
        # sets EI. The handler counts the ticks in TICKS; a source it has no code for is masked off.
        # It uses r1 only, on the stack (the CPU saves the PC and the flags).
        # ---------------------------------------------------------------
        EQU     INT_PEND, 0x50
        EQU     INT_MASK, 0x51
        EQU     INT_WHICH, 0x52
        EQU     TIM_CLOCK, 0x61
        EQU     TIM1_PERIOD, 0x64
        EQU     TIM1_CTL, 0x66
        EQU     TICKS, 0xFFF01         # system variable: milliseconds since reset (wraps after 49 days)

        # sys_init (link r13): uses r1
sys_init:
        lsto    r0, TICKS
        in      r1, r0, TIM_CLOCK      # kHz: the cycles in 1 ms
        out     r1, r0, TIM1_PERIOD
        mov     r1, r0, 1              # run, periodic
        out     r1, r0, TIM1_CTL
        mov     r1, r0, 2              # source 1 only
        out     r1, r0, INT_MASK
        putpsr  psr, r0, EI_MASK       # interrupts on (the flags cleared)
        RTS     ()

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
        in      r1, r0, INT_MASK       # no code for it: only the tick stays enabled
        and     r1, r0, 2
        out     r1, r0, INT_MASK
        mov     pc, r0, ih_next
ih_done:
        POP     (r1)
        rti     pc, pc


        ## Dummy routines for all of the Tube ROM calls

        EQU     MOS,    0x00C8
        
        ORG MOS
NVRDCH: lmov    pc,osrdch

        ORG MOS + (0xCB-0xC8)
        
NVWRCH:                      # &07CB
        lmov    pc,oswrch

        ORG MOS + (0xE0-0xC8)
OSRDCH:                      # &07E0
osrdch:
        lmov    pc,READCHAR

        ORG MOS + (0xE3-0xC8)
        
OSASCI:                      # &07E3
        cmp     r1, r0, 0x0d
        nz.lmov pc,OSWRCH

        ORG MOS + (0xE7-0xC8)
        
OSNEWL:                      # &07E7
        lmov    pc,osnewl_code

        ORG MOS + (0xEC-0xC8)
        
OSWRCR:                      # &07EC
        lmov    r1,0x0D

        ORG MOS + (0xEE-0xC8)
        
oswrch:
OSWRCH:                      # &07EE
        lmov    pc,WRITECHAR

ORG MOS + (0xF1-0xC8)

OSWORD:                      # &FFF1
        RTS     ()

ORG MOS + (0xF4-0xC8)

OSBYTE:                      # &FFF4
        RTS     ()
