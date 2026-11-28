        # opc7sys_plat.s - the platform part of the OPC7 syslib (opc/bcpl/opc7_syslib.s) for the OPC7
        # system (27/11/2026): sysrun.sh gives it to sial2opc.py after opc7_syslib.s, in place of the
        # Tube's opc7_plat_tube.s. See opc7_syslib.s for what each routine does and the registers it may
        # change. They are the jump block's calls (../../doc/jumpblock.md, 28/11/2026: opc7sys_slots.s), which
        # change only r1, r2 and the flags; each call's own return goes back to the syslib.

__plat_wrch:
        lmov    pc, CON_WRCH
__plat_rdch:
        lmov    pc, CON_RDCH
__plat_cputime:
        lmov    pc, KL_TIME_PLEASE     # milliseconds since reset (the 1 kHz tick)
__plat_id:
        lmov    r1, PLATFORM_ID        # 0x0700 (opc7sys_defs.s)
        RTS     ()
