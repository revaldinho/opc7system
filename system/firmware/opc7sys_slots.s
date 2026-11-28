        # opc7sys_slots.s - made by ../mkjump.py from its table: do not edit (see ../../doc/jumpblock.md)
        # The jump block's slots: ljsr r13, <slot> calls the routine through its vector.
        EQU     KL_VERSION,        0x0800
        EQU     KL_TIME_PLEASE,    0x0801
        EQU     KL_TIME_SET,       0x0802
        EQU     KL_DELAY,          0x0803
        EQU     KL_CYCLES,         0x0804
        EQU     KL_CLOCK,          0x0805
        EQU     KL_FLUSH_CACHES,   0x0806
        EQU     KL_SET_VECTOR,     0x0807
        EQU     KL_SET_INTERRUPT,  0x0808
        EQU     TXT_OUTPUT,        0x0820
        EQU     TXT_CLEAR,         0x0821
        EQU     TXT_DRAW_CHAR,     0x0822
        EQU     TXT_SCROLL,        0x0823
        EQU     TXT_SET_CURSOR,    0x0824
        EQU     TXT_GET_CURSOR,    0x0825
        EQU     TXT_CUR_ON,        0x0826
        EQU     TXT_CUR_OFF,       0x0827
        EQU     TXT_SET_COLOURS,   0x0828
        EQU     TXT_GET_COLOURS,   0x0829
        EQU     GRA_PLOT,          0x0840
        EQU     GRA_TEST,          0x0841
        EQU     GRA_LINE,          0x0842
        EQU     SCR_PRESENT,       0x0860
        EQU     SCR_ON,            0x0861
        EQU     SCR_OFF,           0x0862
        EQU     SCR_WAIT_FLYBACK,  0x0863
        EQU     SIO_READ_CHAR,     0x08A0
        EQU     SIO_WAIT_CHAR,     0x08A1
        EQU     SIO_WRITE_CHAR,    0x08A2
        EQU     SIO_TEST,          0x08A3
        EQU     SIO_FLUSH,         0x08A4
        EQU     CON_WRCH,          0x08C0
        EQU     CON_RDCH,          0x08C1
        EQU     CON_READ_CHAR,     0x08C2
        EQU     CON_SET_OUTPUT,    0x08C3
        EQU     IO_IN,             0x08E0
        EQU     IO_OUT,            0x08E1
        EQU     IO_IN_BLOCK,       0x08E2
        EQU     IO_OUT_BLOCK,      0x08E3
        EQU     IO_FILL,           0x08E4
        EQU     JB_BCPL,           0x09E0    # for BCPL: sys(Sys_ext, JB_BCPL, slot, a1, ... a5)
        EQU     JB_N,              40          # the number of vectors
