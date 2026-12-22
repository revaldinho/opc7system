#!/usr/bin/env python3
'''frame2png.py frame.hex [out.png] - a picture of the display's frame as sys_tb.v's +frame writes it
(4096 hex words, 16 a line of 512 pixels, bit 31 the leftmost), white on black, each pixel 2 x 2. With VIDEO=2 (the
colour display, 21/12/2026: 16384 words, then the mode, the display start and the 32 inks) the screen in its mode, in the
inks' first colours, as the monitor shows it (1024 x 768, or 720 x 400 for modes 5-7), the border grey.'''
import struct, sys, zlib

def png(w, h, rows):
    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xFFFFFFFF)
    raw = b''.join(b'\0' + r for r in rows)
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 0, 0, 0, 0)) +
            chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))

words = [int(x, 16) for x in open(sys.argv[1]).read().split()]
out = sys.argv[2] if len(sys.argv) > 2 else sys.argv[1].rsplit('.', 1)[0] + '.png'
if len(words) > 4096:                                    # the colour display's
    mode, start, inks = words[16384], words[16385], words[16386:16418]
    w, h, bpp = [(512, 256, 1), (512, 256, 4), (320, 256, 2), (320, 256, 4), (160, 256, 4), (640, 400, 1), (640, 400, 2),
                 (640, 200, 4)][mode]
    sw, sh = (720, 400) if mode >= 5 else (1024, 768)
    sx, sy = (sw - 80) // w if mode >= 5 else 1024 // 512 if mode <= 1 else 3 * 320 // w, 400 // h if mode >= 5 else 3
    x0 = (sw - w * sx) // 2
    bits = 32 * 16384
    def pixel(x, y):
        b = ((start & 0x1FFFF) * 8 + (start >> 17) + y * w + x) * bpp % bits   # (bits 19-17: the fine scroll)
        v = 0
        for i in range(bpp):
            v = v * 2 + (words[(b + i) // 32] >> (31 - (b + i) % 32) & 1)
        return v
    rgb = [bytes((c >> 8 & 15) * 17 for c in [k]) + bytes([(k >> 4 & 15) * 17, (k & 15) * 17]) for k in inks[:16]]
    grey = bytes([64, 64, 64])
    rows = []
    for y in range(h):
        line = grey * x0 + b''.join(rgb[pixel(x, y)] * sx for x in range(w)) + grey * (sw - x0 - w * sx)
        rows += [line] * sy
    def pngc(w, h, rows):
        def chunk(t, d):
            return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xFFFFFFFF)
        raw = b''.join(b'\0' + r for r in rows)
        return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) +
                chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))
    open(out, 'wb').write(pngc(sw, len(rows), rows))
    print('frame2png.py: %s, mode %d' % (out, mode))
    sys.exit(0)
rows = []
for y in range(256):
    line = bytes(255 if words[16 * y + x // 32] >> (31 - x % 32) & 1 else 0 for x in range(512) for _ in (0, 1))
    rows += [line, line]
open(out, 'wb').write(png(1024, 512, rows))
print('frame2png.py: %s, %d pixels set' % (out, sum(bin(w).count('1') for w in words)))
