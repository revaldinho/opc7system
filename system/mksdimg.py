#!/usr/bin/env python3
'''mksdimg.py out.img [--fat 16|32] [--mb N] [--cli prog.bin] [--add NAME=file ...] - an SD card image for the system's simulation (03/12/2026):
a partition table (MBR) with one partition from sector 2048, as cards come formatted, holding a FAT
filesystem made by mkfs.fat (FAT16 by default, 8 MB, 2 sectors a cluster; FAT32 needs 40 MB or so,
1 sector a cluster), with a fixed volume ID and label (OPC7SYS), and the test files below, put there
with mtools (04/12/2026: fat.b's tests, software/fattest.b), so that what programs read from it
doesn't change between builds. Also out.hex, for sdcard_model.v ($readmemh, a byte a line): only the blocks that
aren't all zero, each after its @address, so a large image loads quickly.
'''
import os, struct, subprocess, sys

args = sys.argv[1:]
if not args or args[0].startswith('-'):
    sys.exit(__doc__)
out, fat, mb = args[0], 16, None
cli = args[args.index('--cli') + 1] if '--cli' in args else None     # a program file to put there as CLI.BIN
if '--fat' in args: fat = int(args[args.index('--fat') + 1])
if '--mb' in args: mb = int(args[args.index('--mb') + 1])
mb = mb or (8 if fat == 16 else 40)
START = 2048                                    # the partition's first sector
size = mb * 1024 * 1024
nsect = size // 512 - START

with open(out, 'wb') as f:
    f.truncate(size)
subprocess.run(['mkfs.fat', '-F', str(fat), '-s', '2' if fat == 16 else '1', '-n', 'OPC7SYS', '-i', '0C7C0DE5',
                '--offset', str(START), out, str(nsect * 512 // 1024)], check=True, capture_output=True,
               env=dict(os.environ, SOURCE_DATE_EPOCH='1764806400'))
# the MBR: one partition entry (not bootable, CHS fields unused: 0xFE 0xFF 0xFF), the signature
entry = struct.pack('<B3sB3sII', 0x00, b'\xfe\xff\xff', 0x06 if fat == 16 else 0x0C, b'\xfe\xff\xff', START, nsect)
with open(out, 'r+b') as f:
    f.seek(446); f.write(entry)
    f.seek(510); f.write(b'\x55\xaa')

# the test files: a short text, a long name, a subdirectory two deep, a file of many clusters (a byte
# pattern: byte i is (i * 7 + i // 1000) & 255), an empty file. mcopy -i image@@offset.
img = '%s@@%d' % (out, START * 512)
ENV = dict(os.environ, SOURCE_DATE_EPOCH='1764806400')   # every file's time 4/12/2025 00:00, for a fixed image
def mt(*a):
    subprocess.run(list(a), check=True, capture_output=True, env=ENV)
def put(name, data):
    subprocess.run(['mcopy', '-i', img, '-', '::' + name], check=True, capture_output=True, input=data, env=ENV)
put('HELLO.TXT', b'Hello from the SD card.\nSecond line.\n')
put('A long file name.txt', b'This file has a long name.\n')
mt('mmd', '-i', img, '::SUBDIR')
mt('mmd', '-i', img, '::SUBDIR/Deeper')
put('SUBDIR/INNER.TXT', b'Inside SUBDIR.\n')
put('SUBDIR/Deeper/end.txt', b'Two directories down.\n')
put('BIG.BIN', bytes((i * 7 + i // 1000) & 255 for i in range(40000)))
put('EMPTY.TXT', b'')
for i in range(40):                       # a root directory of more than one block (16 entries a block)
    put('F%02d.TXT' % i, b'file %d\n' % i)
if cli:
    put('CLI.BIN', open(cli, 'rb').read())
for i, a in enumerate(args):                   # --add NAME=file: more files (a program's .BIN, for the CLI)
    if a == '--add':
        name, src = args[i + 1].split('=', 1)
        put(name, open(src, 'rb').read())

data = open(out, 'rb').read()
with open(os.path.splitext(out)[0] + '.hex', 'w') as h:
    for b in range(0, len(data), 512):
        blk = data[b:b + 512]
        if any(blk):
            h.write('@%x\n' % b)
            h.write('\n'.join('%02x' % x for x in blk) + '\n')
print('mksdimg.py: %s, FAT%d, %d MB, partition from sector %d' % (out, fat, mb, START))
