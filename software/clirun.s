        # clirun.s - a program run as a CLI will run them (03/12/2026, ../doc/storage.md): built for
        # 0x20000 (sial2opc.py --codestart; sysrun.sh builds it with this, from the line below), called
        # twice with CLI_RUN set, so that its end (__plat_exit, opc7sys_plat.s) returns instead of
        # halting. Checks that each call comes back with the registers and the stack as they were.
        # sysrun-with: hello 0x20000
        EQU     PROG, 0x20000
        ORG     0x2000
        mov     r6, r0, s_title
        jsr     r12, r0, puts
        mov     r1, r0, 1
        lsto    r1, CLI_RUN                     # a CLI runs the program: its end returns
        mov     r10, r0, 2                      # two runs
run:    lmov    r5, 0x12345                     # markers in the registers the program must keep
        lmov    r7, 0x0FEDC
        mov     r9, r14                         # the stack pointer
        ljsr    r13, PROG
        mov     r6, r0, s_back
        cmp     r5, r0                          # r5 and r7 as they were, and the stack
        lmov    r2, 0x12345
        cmp     r5, r2
        nz.mov  r6, r0, s_bad
        lmov    r2, 0x0FEDC
        cmp     r7, r2
        nz.mov  r6, r0, s_bad
        cmp     r14, r9
        nz.mov  r6, r0, s_bad
        jsr     r12, r0, puts
        sub     r10, r0, 1
        nz.mov  pc, r0, run
        lsto    r0, CLI_RUN
        halt    r0, r0, 0x0999
        mov     pc, r0, 0
        # puts (link r12): the string at r6, a character a word, ending with 0; uses r1, r2, r6
puts:   ld      r1, r6
        z.mov   pc, r12
        ljsr    r13, SIO_WRITE_CHAR
        add     r6, r0, 1
        mov     pc, r0, puts
s_title: WORD   99, 108, 105, 114, 117, 110, 10, 0       # "clirun\n"
s_back: WORD    98, 97, 99, 107, 44, 32, 114, 101, 103, 105, 115, 116, 101, 114, 115, 32, 107, 101, 112, 116, 10, 0       # "back, registers kept\n"
s_bad:  WORD    98, 97, 99, 107, 44, 32, 114, 101, 103, 105, 115, 116, 101, 114, 115, 32, 99, 104, 97, 110, 103, 101, 100, 10, 0       # "back, registers changed\n"
