#!/usr/bin/env python3
'''mkbin.py prog.hex out.bin [--entry ADDR] [--bad-sum] - a program file for the SD card (04/12/2026,
../doc/storage.md section 5): from an opc7asm.py image (sparse $readmemh), its words from 0x02000 up,
lowest to highest (gaps as zeros), after an 8-word header, each word 4 bytes, the lowest first:

  0 "OPC7" (0x3743504F)  1 load address  2 words  3 entry (default: the load address; hex)
  4 checksum: the words and it sum to 0 (mod 2**32)  5 version, 1  6, 7 zero

The boot ROM (firmware/opc7sys_boot.s) loads CLI.BIN in this form, and the CLI programs. --bad-sum
spoils the checksum, for the boot's test.
'''
import struct, sys
sys.path.insert(0, __import__('os').path.dirname(__file__))
from sysload import read_image

args = sys.argv[1:]
if len(args) < 2 or args[0].startswith('-'):
    sys.exit(__doc__)
words = read_image(args[0])
lo, hi = min(words), max(words)
entry = int(args[args.index('--entry') + 1], 16) if '--entry' in args else lo
body = [words.get(a, 0) for a in range(lo, hi + 1)]
csum = -sum(body) & 0xFFFFFFFF
if '--bad-sum' in args:
    csum ^= 1
head = [0x3743504F, lo, len(body), entry, csum, 1, 0, 0]
with open(args[1], 'wb') as f:
    f.write(struct.pack('<%dI' % (8 + len(body)), *(head + body)))
print('mkbin.py: %s, %d words at 0x%05x, entry 0x%05x' % (args[1], len(body), lo, entry))
