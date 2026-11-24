# OPC7HP system software

BCPL programs for the OPC7HP system (`../system`). For now they are compiled to SIAL and translated
by `../opc/bcpl/sial2opc.py`; `../system/sysrun.sh <prog>` builds `<prog>.sial` from here and runs it
in simulation. Assembler programs (`<prog>.s`) run the same way: `frametest` (the display's frame and
control register from the CPU) and `vidpat` (a test pattern that stays on the screen), both with
`VIDEO=1`.
