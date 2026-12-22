        # opc7sys_jump.s - made by ../mkjump.py from its table: do not edit (see ../../doc/jumpblock.md)
        # Each slot jumps through its vector (JV + k, in the system space); KL SET VECTOR changes one.

        # the vectors at reset (jb_init copies them), then the slots' map: the last of the tables (no ORG)
jb_defaults:
        WORD    kl_version
        WORD    kl_time_please
        WORD    kl_time_set
        WORD    kl_delay
        WORD    kl_cycles
        WORD    kl_clock
        WORD    kl_flush_caches
        WORD    kl_set_vector
        WORD    kl_set_interrupt
        WORD    txt_output
        WORD    txt_clear
        WORD    txt_draw_char
        WORD    txt_scroll
        WORD    txt_set_cursor
        WORD    txt_get_cursor
        WORD    txt_cur_on
        WORD    txt_cur_off
        WORD    txt_set_colours
        WORD    txt_get_colours
        WORD    txt_output_raw
        WORD    txt_set_matrix
        WORD    txt_get_matrix
        WORD    txt_set_inverse
        WORD    txt_set_pen
        WORD    txt_set_paper
        WORD    txt_get_pen
        WORD    gra_plot
        WORD    gra_test
        WORD    gra_line
        WORD    gra_fill_rect
        WORD    gra_fill_triangle
        WORD    gra_set_pen
        WORD    gra_get_pen
        WORD    scr_present
        WORD    scr_on
        WORD    scr_off
        WORD    scr_wait_flyback
        WORD    scr_set_mode
        WORD    scr_get_mode
        WORD    scr_mode_info
        WORD    scr_set_screens
        WORD    scr_get_screens
        WORD    scr_set_ink
        WORD    scr_get_ink
        WORD    scr_set_border
        WORD    scr_set_flashing
        WORD    km_read_char
        WORD    km_wait_char
        WORD    km_test_escape
        WORD    km_get_shift
        WORD    km_flush
        WORD    km_test_key
        WORD    sio_read_char
        WORD    sio_wait_char
        WORD    sio_write_char
        WORD    sio_test
        WORD    sio_flush
        WORD    con_wrch
        WORD    con_rdch
        WORD    con_read_char
        WORD    con_set_output
        WORD    con_test_escape
        WORD    io_in
        WORD    io_out
        WORD    io_in_block
        WORD    io_out_block
        WORD    io_fill
        WORD    sd_init
        WORD    sd_read_block
        WORD    sd_status
        WORD    sd_write_block

        # KL SET VECTOR's map of the slots: a word a pack, its calls << 16 | its first k
jb_packs:
        WORD    0x00090000           # KL
        WORD    0x00110009           # TXT
        WORD    0x0007001A           # GRA
        WORD    0x000D0021           # SCR
        WORD    0x0006002E           # KM
        WORD    0x00050034           # SIO
        WORD    0x00050039           # CON
        WORD    0x0005003E           # IO
        WORD    0x00040043           # SD
        WORD    0x00000000           # -
        WORD    0x00000000           # -
        WORD    0x00000000           # -
        WORD    0x00000000           # -
        WORD    0x00000000           # -
        WORD    0x00000000           # -
        WORD    0x00000000           # JB_BCPL

        ORG     0x0800                 # KL
        lld     pc, JV + 0              # KL VERSION
        lld     pc, JV + 1              # KL TIME PLEASE
        lld     pc, JV + 2              # KL TIME SET
        lld     pc, JV + 3              # KL DELAY
        lld     pc, JV + 4              # KL CYCLES
        lld     pc, JV + 5              # KL CLOCK
        lld     pc, JV + 6              # KL FLUSH CACHES
        lld     pc, JV + 7              # KL SET VECTOR
        lld     pc, JV + 8              # KL SET INTERRUPT

        ORG     0x0820                 # TXT
        lld     pc, JV + 9              # TXT OUTPUT
        lld     pc, JV + 10             # TXT CLEAR
        lld     pc, JV + 11             # TXT DRAW CHAR
        lld     pc, JV + 12             # TXT SCROLL
        lld     pc, JV + 13             # TXT SET CURSOR
        lld     pc, JV + 14             # TXT GET CURSOR
        lld     pc, JV + 15             # TXT CUR ON
        lld     pc, JV + 16             # TXT CUR OFF
        lld     pc, JV + 17             # TXT SET COLOURS
        lld     pc, JV + 18             # TXT GET COLOURS
        lld     pc, JV + 19             # TXT OUTPUT RAW
        lld     pc, JV + 20             # TXT SET MATRIX
        lld     pc, JV + 21             # TXT GET MATRIX
        lld     pc, JV + 22             # TXT SET INVERSE
        lld     pc, JV + 23             # TXT SET PEN
        lld     pc, JV + 24             # TXT SET PAPER
        lld     pc, JV + 25             # TXT GET PEN

        ORG     0x0840                 # GRA
        lld     pc, JV + 26             # GRA PLOT
        lld     pc, JV + 27             # GRA TEST
        lld     pc, JV + 28             # GRA LINE
        lld     pc, JV + 29             # GRA FILL RECT
        lld     pc, JV + 30             # GRA FILL TRIANGLE
        lld     pc, JV + 31             # GRA SET PEN
        lld     pc, JV + 32             # GRA GET PEN

        ORG     0x0860                 # SCR
        lld     pc, JV + 33             # SCR PRESENT
        lld     pc, JV + 34             # SCR ON
        lld     pc, JV + 35             # SCR OFF
        lld     pc, JV + 36             # SCR WAIT FLYBACK
        lld     pc, JV + 37             # SCR SET MODE
        lld     pc, JV + 38             # SCR GET MODE
        lld     pc, JV + 39             # SCR MODE INFO
        lld     pc, JV + 40             # SCR SET SCREENS
        lld     pc, JV + 41             # SCR GET SCREENS
        lld     pc, JV + 42             # SCR SET INK
        lld     pc, JV + 43             # SCR GET INK
        lld     pc, JV + 44             # SCR SET BORDER
        lld     pc, JV + 45             # SCR SET FLASHING

        ORG     0x0880                 # KM
        lld     pc, JV + 46             # KM READ CHAR
        lld     pc, JV + 47             # KM WAIT CHAR
        lld     pc, JV + 48             # KM TEST ESCAPE
        lld     pc, JV + 49             # KM GET SHIFT
        lld     pc, JV + 50             # KM FLUSH
        lld     pc, JV + 51             # KM TEST KEY

        ORG     0x08A0                 # SIO
        lld     pc, JV + 52             # SIO READ CHAR
        lld     pc, JV + 53             # SIO WAIT CHAR
        lld     pc, JV + 54             # SIO WRITE CHAR
        lld     pc, JV + 55             # SIO TEST
        lld     pc, JV + 56             # SIO FLUSH

        ORG     0x08C0                 # CON
        lld     pc, JV + 57             # CON WRCH
        lld     pc, JV + 58             # CON RDCH
        lld     pc, JV + 59             # CON READ CHAR
        lld     pc, JV + 60             # CON SET OUTPUT
        lld     pc, JV + 61             # CON TEST ESCAPE

        ORG     0x08E0                 # IO
        lld     pc, JV + 62             # IO IN
        lld     pc, JV + 63             # IO OUT
        lld     pc, JV + 64             # IO IN BLOCK
        lld     pc, JV + 65             # IO OUT BLOCK
        lld     pc, JV + 66             # IO FILL

        ORG     0x0900                 # SD
        lld     pc, JV + 67             # SD INIT
        lld     pc, JV + 68             # SD READ BLOCK
        lld     pc, JV + 69             # SD STATUS
        lld     pc, JV + 70             # SD WRITE BLOCK

        ORG     0x09E0
        lmov    pc, jb_bcpl            # JB_BCPL
