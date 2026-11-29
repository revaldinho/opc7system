#!/usr/bin/env python3
'''frame2png.py frame.hex [out.png] - a picture of the display's frame as sys_tb.v's +frame writes it
(4096 hex words, 16 a line of 512 pixels, bit 31 the leftmost), white on black, each pixel 2 x 2.'''
import struct, sys, zlib

def png(w, h, rows):
    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xFFFFFFFF)
    raw = b''.join(b'\0' + r for r in rows)
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 0, 0, 0, 0)) +
            chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))

words = [int(x, 16) for x in open(sys.argv[1]).read().split()]
rows = []
for y in range(256):
    line = bytes(255 if words[16 * y + x // 32] >> (31 - x % 32) & 1 else 0 for x in range(512) for _ in (0, 1))
    rows += [line, line]
out = sys.argv[2] if len(sys.argv) > 2 else sys.argv[1].rsplit('.', 1)[0] + '.png'
open(out, 'wb').write(png(1024, 512, rows))
print('frame2png.py: %s, %d pixels set' % (out, sum(bin(w).count('1') for w in words)))
