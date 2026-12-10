#!/usr/bin/env python3
'''mkkeys.py - the PS/2 keyboard's tables for the boot ROM (firmware/opc7sys_keys.s), from the layout
below: scan code set 2, as keyboards send it (30/11/2026). Run it after changing the layout:
python3 mkkeys.py [uk|us] (default uk: the user's keyboard).

  km_table   128 words, one for each code 0x00-0x7F without a prefix: the key's character in bits
             7-0 and its shifted character in bits 15-8 (0: no character; the modifier keys are
             handled in opc7sys_km.s, not here)
  km_ext     the keys sent with an E0 prefix: (code << 8) | character, ending with 0

Keys without an ASCII code (../doc/jumpblock.md, KM): 0x80 up, 0x81 down, 0x82 left, 0x83 right,
0x84 Home, 0x85 End, 0x86 Page Up, 0x87 Page Down, 0x88 Insert, 0x89 Delete (10/12/2026; it was DEL,
0x7F, which terminals send for Backspace), 0x91-0x9C F1-F12. Backspace BS (8), Tab 9, Enter CR (13), Esc 27. The keypad gives its digits and symbols
whatever Num Lock says. F7's code is 0x83, beyond the table: opc7sys_km.s turns it into 0x97 itself.
UK (the default) differs from US in a few keys: Shift+2 ", Shift+3 a pound sign (Latin-1 0xA3, as the
font has it), the ' key's shifted @, # and ~ by Enter (US \\ and |), \\ and | on the extra key by the
left Shift (0x61, none on US keyboards), and the ` key's shifted not sign (Latin-1 0xAC).
'''
import os, sys

UP, DOWN, LEFT, RIGHT, HOME, END, PGUP, PGDN, INS, DEL = range(0x80, 0x8A)
F = {n: 0x90 + n for n in range(1, 13)}          # F1-F12: 0x91-0x9C

# (scan code, character, shifted character)
LAYOUT = [
    (0x0E, '`', '~'), (0x16, '1', '!'), (0x1E, '2', '@'), (0x26, '3', '#'), (0x25, '4', '$'),
    (0x2E, '5', '%'), (0x36, '6', '^'), (0x3D, '7', '&'), (0x3E, '8', '*'), (0x46, '9', '('),
    (0x45, '0', ')'), (0x4E, '-', '_'), (0x55, '=', '+'), (0x66, 8, 8), (0x0D, 9, 9),
    (0x15, 'q', 'Q'), (0x1D, 'w', 'W'), (0x24, 'e', 'E'), (0x2D, 'r', 'R'), (0x2C, 't', 'T'),
    (0x35, 'y', 'Y'), (0x3C, 'u', 'U'), (0x43, 'i', 'I'), (0x44, 'o', 'O'), (0x4D, 'p', 'P'),
    (0x54, '[', '{'), (0x5B, ']', '}'), (0x5D, '\\', '|'),
    (0x1C, 'a', 'A'), (0x1B, 's', 'S'), (0x23, 'd', 'D'), (0x2B, 'f', 'F'), (0x34, 'g', 'G'),
    (0x33, 'h', 'H'), (0x3B, 'j', 'J'), (0x42, 'k', 'K'), (0x4B, 'l', 'L'), (0x4C, ';', ':'),
    (0x52, "'", '"'), (0x5A, 13, 13),
    (0x1A, 'z', 'Z'), (0x22, 'x', 'X'), (0x21, 'c', 'C'), (0x2A, 'v', 'V'), (0x32, 'b', 'B'),
    (0x31, 'n', 'N'), (0x3A, 'm', 'M'), (0x41, ',', '<'), (0x49, '.', '>'), (0x4A, '/', '?'),
    (0x29, ' ', ' '), (0x76, 27, 27),
    # function keys (F7, 0x83, in opc7sys_km.s)
    (0x05, F[1], F[1]), (0x06, F[2], F[2]), (0x04, F[3], F[3]), (0x0C, F[4], F[4]), (0x03, F[5], F[5]),
    (0x0B, F[6], F[6]), (0x0A, F[8], F[8]), (0x01, F[9], F[9]), (0x09, F[10], F[10]),
    (0x78, F[11], F[11]), (0x07, F[12], F[12]),
    # the keypad
    (0x70, '0', '0'), (0x69, '1', '1'), (0x72, '2', '2'), (0x7A, '3', '3'), (0x6B, '4', '4'),
    (0x73, '5', '5'), (0x74, '6', '6'), (0x6C, '7', '7'), (0x75, '8', '8'), (0x7D, '9', '9'),
    (0x71, '.', '.'), (0x7C, '*', '*'), (0x7B, '-', '-'), (0x79, '+', '+'),
]
# E0 codes: the cursor and editing keys, the keypad's / and Enter
EXT = [(0x75, UP), (0x72, DOWN), (0x6B, LEFT), (0x74, RIGHT), (0x6C, HOME), (0x69, END), (0x7D, PGUP),
       (0x7A, PGDN), (0x70, INS), (0x71, DEL), (0x4A, ord('/')), (0x5A, 13)]

# UK: the US layout with these keys changed or added
UK = [(0x0E, '`', 0xAC), (0x1E, '2', '"'), (0x26, '3', 0xA3), (0x52, "'", '@'), (0x5D, '#', '~'),
      (0x61, '\\', '|')]

layout = sys.argv[1] if len(sys.argv) > 1 else 'uk'
assert layout in ('uk', 'us'), 'mkkeys.py [uk|us]'
if layout == 'uk':
    LAYOUT = [k for k in LAYOUT if k[0] not in [u[0] for u in UK]] + UK

def code(c):
    return ord(c) if isinstance(c, str) else c

table = [0] * 128
for sc, c, s in LAYOUT:
    assert table[sc] == 0, hex(sc)
    table[sc] = code(c) | code(s) << 8

d = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(d, 'firmware', 'opc7sys_keys.s'), 'w') as f:
    f.write('        # opc7sys_keys.s - made by ../mkkeys.py: do not edit (the PS/2 keyboard\'s tables, %s layout)\n' % layout.upper())
    f.write('        # km_table: for scan codes 0x00-0x7F, the character | the shifted character << 8\n')
    f.write('km_table:\n')
    for i in range(0, 128, 8):
        f.write('        WORD    %s    # 0x%02X\n' % (', '.join('0x%04X' % w for w in table[i:i + 8]), i))
    f.write('        # km_ext: the E0 keys, code << 8 | character, ending with 0\nkm_ext:\n')
    f.write('        WORD    %s, 0\n' % ', '.join('0x%04X' % (sc << 8 | c) for sc, c in EXT))
print('mkkeys.py: %s layout, %d keys, %d E0 keys' % (layout.upper(), len(LAYOUT), len(EXT)))
