#!/usr/bin/env python3
'''mkjump.py - the OPC7 system's jump block (../doc/jumpblock.md), from the table below, written as

  firmware/opc7sys_slots.s  EQUs of every call's slot address (for the ROM and every program)
  firmware/opc7sys_jump.s   the slots themselves (ORG 0x0800), each `lld pc, JV + k` through its vector
                            in RAM, for the ROM, and the vectors' initial values (jb_defaults: the routines)
                            and the slots' map for KL SET VECTOR (jb_packs), the last of the tables (assembled
                            at TBL into the table ROM, copied to RAM at reset)
  ../software/opc7sys_slots.h  the same addresses for BCPL (GET by opc7sys.h)

Run it after changing the table: python3 mkjump.py. A call's routine is the label pack_name in lower
case (txt_output for TXT OUTPUT), in firmware/opc7sys_rom.s, opc7sys_screen.s, opc7sys_colour.s, opc7sys_km.s or opc7sys_sd.s. New calls go at the end of their
pack, so that no slot moves; k, a vector's number, is the call's place in the whole table (the vectors
are reset to these at reset and at each g, by jb_init).
'''
import os

BASE, PACK = 0x0800, 32
TABLE = [   # (pack number, pack, [calls])
    (0, 'KL',  ['VERSION', 'TIME_PLEASE', 'TIME_SET', 'DELAY', 'CYCLES', 'CLOCK', 'FLUSH_CACHES',
                'SET_VECTOR', 'SET_INTERRUPT']),
    (1, 'TXT', ['OUTPUT', 'CLEAR', 'DRAW_CHAR', 'SCROLL', 'SET_CURSOR', 'GET_CURSOR', 'CUR_ON', 'CUR_OFF',
                'SET_COLOURS', 'GET_COLOURS', 'OUTPUT_RAW', 'SET_MATRIX', 'GET_MATRIX',
                'SET_INVERSE', 'SET_PEN', 'SET_PAPER', 'GET_PEN']),   # (OUTPUT_RAW: 09/12/2026; MATRIX: 14/12; INVERSE: 16/12; PEN: 21/12)
    (2, 'GRA', ['PLOT', 'TEST', 'LINE', 'FILL_RECT', 'FILL_TRIANGLE', 'SET_PEN', 'GET_PEN']),   # (fills, pen: 05/12/2026)
    (3, 'SCR', ['PRESENT', 'ON', 'OFF', 'WAIT_FLYBACK', 'SET_MODE', 'GET_MODE', 'MODE_INFO',
                'SET_SCREENS', 'GET_SCREENS', 'SET_INK', 'GET_INK', 'SET_BORDER', 'SET_FLASHING']),   # (modes: 05/12/2026; colour: 21/12)
    (4, 'KM',  ['READ_CHAR', 'WAIT_CHAR', 'TEST_ESCAPE', 'GET_SHIFT', 'FLUSH', 'TEST_KEY']),   # the keyboard (30/11/2026; TEST_KEY 14/12)
    (5, 'SIO', ['READ_CHAR', 'WAIT_CHAR', 'WRITE_CHAR', 'TEST', 'FLUSH']),
    (6, 'CON', ['WRCH', 'RDCH', 'READ_CHAR', 'SET_OUTPUT', 'TEST_ESCAPE']),   # (TEST_ESCAPE: 22/12/2026)
    (7, 'IO',  ['IN', 'OUT', 'IN_BLOCK', 'OUT_BLOCK', 'FILL']),
    (8, 'SD',  ['INIT', 'READ_BLOCK', 'STATUS', 'WRITE_BLOCK']),   # the SD card (03/12/2026, opc7sys_sd.s; write 04/12)
]
BCPL_ENTRY = BASE + 15 * PACK     # 0x09E0: sys(Sys_ext, JB_BCPL, slot, a1...a5), not a call of its own

d = os.path.dirname(os.path.abspath(__file__))
calls = [(p, n, i, BASE + PACK * pn + i) for pn, p, names in TABLE for i, n in enumerate(names)]
head = '%s - made by %smkjump.py from its table: do not edit (see %sdoc/jumpblock.md)'

with open(os.path.join(d, 'firmware', 'opc7sys_slots.s'), 'w') as f:
    f.write('        # ' + head % ('opc7sys_slots.s', '../', '../../') + '\n')
    f.write('        # The jump block\'s slots: ljsr r13, <slot> calls the routine through its vector.\n')
    for p, n, i, a in calls:
        f.write('        EQU     %-18s 0x%04X\n' % (p + '_' + n + ',', a))
    f.write('        EQU     %-18s 0x%04X    # for BCPL: sys(Sys_ext, JB_BCPL, slot, a1, ... a5)\n'
            % ('JB_BCPL,', BCPL_ENTRY))
    f.write('        EQU     %-18s %d          # the number of vectors\n' % ('JB_N,', len(calls)))

with open(os.path.join(d, 'firmware', 'opc7sys_jump.s'), 'w') as f:
    f.write('        # ' + head % ('opc7sys_jump.s', '../', '../../') + '\n')
    f.write('        # Each slot jumps through its vector (JV + k, in the system space); KL SET VECTOR changes one.\n')
    f.write('\n        # the vectors at reset (jb_init copies them), then the slots\' map: the last of the tables (no ORG)\njb_defaults:\n')
    for p, n, i, a in calls:
        f.write('        WORD    %s\n' % (p + '_' + n).lower())
    # each pack's calls and its first call's k, for KL SET VECTOR (14/12/2026: it read the slot's own
    # word before, but the ROM is never read as data now)
    f.write('\n        # KL SET VECTOR\'s map of the slots: a word a pack, its calls << 16 | its first k\njb_packs:\n')
    k, packs = 0, {}
    for pn, p, names in TABLE:
        packs[pn] = (len(names), k, p)
        k += len(names)
    for pn in range(16):
        n, k0, p = packs.get(pn, (0, 0, ''))
        f.write('        WORD    0x%08X           # %s\n' % (n << 16 | k0, p or ('JB_BCPL' if pn == 15 else '-')))
    k = 0
    for pn, p, names in TABLE:
        if not names:
            continue
        f.write('\n        ORG     0x%04X                 # %s\n' % (BASE + PACK * pn, p))
        for n in names:
            f.write('        lld     pc, JV + %-2d             # %s %s\n' % (k, p, n.replace('_', ' ')))
            k += 1
    f.write('\n        ORG     0x%04X\n        lmov    pc, jb_bcpl            # JB_BCPL\n' % BCPL_ENTRY)

with open(os.path.join(d, '..', 'software', 'opc7sys_slots.h'), 'w') as f:
    f.write('// ' + head % ('opc7sys_slots.h', '../system/', '../') + '\n')
    f.write('// The jump block\'s slots, for sys(Sys_ext, slot, a) or callrom(slot, a, b, c, d, e) (opc7sys.h)\n')
    f.write('MANIFEST {\n')
    for p, n, i, a in calls:
        f.write('  %s = #x%04X\n' % (p + '_' + n, a))
    f.write('  JB_BCPL = #x%04X\n}\n' % BCPL_ENTRY)
print('mkjump.py: %d calls' % len(calls))
