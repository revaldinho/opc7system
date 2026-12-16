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
        WORD    0x000E0009           # TXT
        WORD    0x00070017           # GRA
        WORD    0x0007001E           # SCR
        WORD    0x00060025           # KM
        WORD    0x0005002B           # SIO
        WORD    0x00040030           # CON
        WORD    0x00050034           # IO
        WORD    0x00040039           # SD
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

        ORG     0x0840                 # GRA
        lld     pc, JV + 23             # GRA PLOT
        lld     pc, JV + 24             # GRA TEST
        lld     pc, JV + 25             # GRA LINE
        lld     pc, JV + 26             # GRA FILL RECT
        lld     pc, JV + 27             # GRA FILL TRIANGLE
        lld     pc, JV + 28             # GRA SET PEN
        lld     pc, JV + 29             # GRA GET PEN

        ORG     0x0860                 # SCR
        lld     pc, JV + 30             # SCR PRESENT
        lld     pc, JV + 31             # SCR ON
        lld     pc, JV + 32             # SCR OFF
        lld     pc, JV + 33             # SCR WAIT FLYBACK
        lld     pc, JV + 34             # SCR SET MODE
        lld     pc, JV + 35             # SCR GET MODE
        lld     pc, JV + 36             # SCR MODE INFO

        ORG     0x0880                 # KM
        lld     pc, JV + 37             # KM READ CHAR
        lld     pc, JV + 38             # KM WAIT CHAR
        lld     pc, JV + 39             # KM TEST ESCAPE
        lld     pc, JV + 40             # KM GET SHIFT
        lld     pc, JV + 41             # KM FLUSH
        lld     pc, JV + 42             # KM TEST KEY

        ORG     0x08A0                 # SIO
        lld     pc, JV + 43             # SIO READ CHAR
        lld     pc, JV + 44             # SIO WAIT CHAR
        lld     pc, JV + 45             # SIO WRITE CHAR
        lld     pc, JV + 46             # SIO TEST
        lld     pc, JV + 47             # SIO FLUSH

        ORG     0x08C0                 # CON
        lld     pc, JV + 48             # CON WRCH
        lld     pc, JV + 49             # CON RDCH
        lld     pc, JV + 50             # CON READ CHAR
        lld     pc, JV + 51             # CON SET OUTPUT

        ORG     0x08E0                 # IO
        lld     pc, JV + 52             # IO IN
        lld     pc, JV + 53             # IO OUT
        lld     pc, JV + 54             # IO IN BLOCK
        lld     pc, JV + 55             # IO OUT BLOCK
        lld     pc, JV + 56             # IO FILL

        ORG     0x0900                 # SD
        lld     pc, JV + 57             # SD INIT
        lld     pc, JV + 58             # SD READ BLOCK
        lld     pc, JV + 59             # SD STATUS
        lld     pc, JV + 60             # SD WRITE BLOCK

        ORG     0x09E0
        lmov    pc, jb_bcpl            # JB_BCPL
