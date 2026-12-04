'''sdapply.py image.img sdwrites.hex out.img - the card image after a simulation's writes (04/12/2026):
sdcard_model.v logs each block written by CMD24 to sdwrites.hex (its number, 8 hex digits, then its
512 bytes); this applies them, in order, to a copy of the image the run started with, so that fsck.fat
and mtools can look at what the system did to the filesystem.'''
import sys
src, log, out = sys.argv[1:4]
img = bytearray(open(src, 'rb').read())
n = 0
for line in open(log):
    line = line.strip()
    if not line:
        continue
    b = int(line[:8], 16)
    data = bytes.fromhex(line[8:])
    assert len(data) == 512, 'sdapply.py: a short block in the log'
    img[b * 512:(b + 1) * 512] = data
    n += 1
open(out, 'wb').write(img)
print('sdapply.py: %d blocks written' % n, file=sys.stderr)
