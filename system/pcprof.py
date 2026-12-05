#!/usr/bin/env python3
# pcprof.py prog.lst pcs.txt [n] - a profile from sys_tb.v's +pcsample: each sample counted against the
# label (a function: not one of the compiler's L<n> labels) at or before its address in the listing.
import sys, re, bisect, collections
labs = []
for l in open(sys.argv[1]):
    m = re.match(r'([0-9a-f]{8})\s+([A-Za-z_][A-Za-z0-9_]*):', l)
    if m and not re.search(r'_L\d+$|^L\d+$', m.group(2)): labs.append((int(m.group(1), 16), m.group(2)))
labs.sort(); addrs = [a for a, _ in labs]
c = collections.Counter(); tot = 0
for l in open(sys.argv[2]):
    try: pc = int(l, 16)
    except ValueError: continue
    i = bisect.bisect_right(addrs, pc) - 1
    c[labs[i][1] if i >= 0 else '?'] += 1; tot += 1
n = int(sys.argv[3]) if len(sys.argv) > 3 else 30
for k, v in c.most_common(n): print('%6.2f%%  %s' % (100.0 * v / tot, k))
print('%d samples' % tot)
