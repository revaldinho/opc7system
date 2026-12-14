#!/usr/bin/env python3
'''
mkfont.py - make the display's character set (opc7sys_font.s, 256 characters of 8 x 8, 512 words)

  mkfont.py unscii-8.hex > firmware/opc7sys_font.s       from UNSCII (http://viznut.fi/unscii/unscii-8.hex)
  mkfont.py --bin file [offset] > ...           from 2048 bytes, 8 a character (e.g. a ROM image's set)

A character is two words: its rows 0-3, then 4-7, the first row in the top byte and the leftmost pixel
in the top bit of each byte. From UNSCII: 0x20-0x7E ASCII, 0xA0-0xFF Latin-1, 0x80-0x8F the quadrant
blocks (bits 0-3 upper left, upper right, lower left, lower right), 0x90-0x9F light lines (bits 0-3 up,
right, down, left), 0x00-0x1F and 0x7F the symbols of the PC's character set (0x00 blank; 0x0F and 0x7F, not in unscii-8, a currency sign and a shade).
'''
import sys
PC = ' ☺☻♥♦♣♠•◘○◙♂♀♪♫¤' \
     '►◄↕‼¶§▬↨↑↓→←∟↔▲▼'
LINES = ' ╵╶└╷│┌├╴┘─┴┐┤┬┼'
def codepoint(c):
    return (ord(PC[c]) if c < 0x20 else 0x2592 if c == 0x7F else ord(LINES[c - 0x90]) if 0x90 <= c < 0xA0 else c)
def quadrants(n):
    top = (0xF0 if n & 1 else 0) | (0x0F if n & 2 else 0)
    bot = (0xF0 if n & 4 else 0) | (0x0F if n & 8 else 0)
    return bytes([top] * 4 + [bot] * 4)
def main(a):
    missing = []
    if a[0] == '--bin':
        data = open(a[1], 'rb').read()[int(a[2], 0) if len(a) > 2 else 0:][:2048]
        if len(data) != 2048: sys.exit('mkfont: 2048 bytes needed')
        src = 'a binary character set'
    else:
        g = dict((int(l.split(':')[0], 16), l.split(':')[1].strip()) for l in open(a[0]))
        data = b''
        for c in range(256):
            if 0x80 <= c < 0x90: d = quadrants(c - 0x80)
            elif c == 0 or c == 0x90: d = bytes(8)
            else:
                h = g.get(codepoint(c))
                if h is None or len(h) != 16: missing.append(c); h = '0' * 16
                d = bytes.fromhex(h)
            data += d
        src = 'unscii-8 of UNSCII 2.1 by Viznut (public domain), http://viznut.fi/unscii/'
    if missing: print('mkfont: no 8x8 glyph for', ' '.join('%02x' % c for c in missing), file=sys.stderr)
    print('        # opc7sys_font.s - the display\'s 8 x 8 characters, made by mkfont.py from')
    print('        # %s' % src)
    print('        # Two words a character: rows 0-3, rows 4-7, the first row in the top byte. The first of the')
    print('        # tables (assembled at TBL into the table ROM, copied to RAM from 0 at reset), so at RAM 0.')
    print('        ORG     TBL')
    print('font:')
    for c in range(0, 256, 2):
        w = [int.from_bytes(data[8 * c + 4 * k:8 * c + 4 * k + 4], 'big') for k in range(4)]
        print('        WORD    %s       # %02x' % (', '.join('0x%08X' % x for x in w), c))
main(sys.argv[1:])
