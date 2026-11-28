        # opc7sys_plat.s - the platform part of the OPC7 syslib (opc/bcpl/opc7_syslib.s) for the OPC7
        # system (27/11/2026): sysrun.sh gives it to sial2opc.py after opc7_syslib.s, in place of the
        # Tube's opc7_plat_tube.s. See opc7_syslib.s for what each routine does and the registers it may
        # change. For now they use the boot ROM's routines (opc7sys_rom.s) and its tick directly; with
        # the jump block (../doc/jumpblock.md) they become its CON and KL calls.

        EQU     PLAT_TICKS, 0xFFF01    # the ROM's sys_ticks: milliseconds since reset (the 1 kHz tick)
        EQU     PLAT_ID, 0x0700        # this system's number for sys(Sys_platform)

__plat_wrch:
        lmov    pc, WRITECHAR          # the UART (uses r2); its RTS returns to the caller
__plat_rdch:
        lmov    pc, READCHAR           # the UART
__plat_cputime:
        lld     r1, PLAT_TICKS
        RTS     ()
__plat_id:
        mov     r1, r0, PLAT_ID
        RTS     ()
