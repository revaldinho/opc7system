#!/usr/bin/env python3
'''mksdimg.py out.img [--fat 16|32] [--mb N] - an SD card image for the system's simulation (03/12/2026):
a partition table (MBR) with one partition from sector 2048, as cards come formatted, holding a FAT
filesystem made by mkfs.fat (FAT16 by default, 8 MB; FAT32 needs 40 MB or so), with one sector a
cluster and a fixed volume ID and label (OPC7SYS), so that what programs read from it doesn't change
between builds. Also out.hex, for sdcard_model.v ($readmemh, a byte a line): only the blocks that
aren't all zero, each after its @address, so a large image loads quickly.
'''
import os, struct, subprocess, sys

args = sys.argv[1:]
if not args or args[0].startswith('-'):
    sys.exit(__doc__)
out, fat, mb = args[0], 16, None
if '--fat' in args: fat = int(args[args.index('--fat') + 1])
if '--mb' in args: mb = int(args[args.index('--mb') + 1])
mb = mb or (8 if fat == 16 else 40)
START = 2048                                    # the partition's first sector
size = mb * 1024 * 1024
nsect = size // 512 - START

with open(out, 'wb') as f:
    f.truncate(size)
subprocess.run(['mkfs.fat', '-F', str(fat), '-s', '1', '-n', 'OPC7SYS', '-i', '0C7C0DE5',
                '--offset', str(START), out, str(nsect * 512 // 1024)], check=True, capture_output=True)
# the MBR: one partition entry (not bootable, CHS fields unused: 0xFE 0xFF 0xFF), the signature
entry = struct.pack('<B3sB3sII', 0x00, b'\xfe\xff\xff', 0x06 if fat == 16 else 0x0C, b'\xfe\xff\xff', START, nsect)
with open(out, 'r+b') as f:
    f.seek(446); f.write(entry)
    f.seek(510); f.write(b'\x55\xaa')

data = open(out, 'rb').read()
with open(os.path.splitext(out)[0] + '.hex', 'w') as h:
    for b in range(0, len(data), 512):
        blk = data[b:b + 512]
        if any(blk):
            h.write('@%x\n' % b)
            h.write('\n'.join('%02x' % x for x in blk) + '\n')
print('mksdimg.py: %s, FAT%d, %d MB, partition from sector %d' % (out, fat, mb, START))
