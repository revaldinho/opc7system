#!/usr/bin/env python3
# place.py PLACED.json ... - where nextpnr put things (19/12/2026), from a placed design (nextpnr's --write; the
# Tang Nano's build keeps them as build/<prog>/pnr_[sr]<seed>.json, the ULX3S's needs --write added): every
# block RAM by name and site, then per hierarchy (sys.cpu, sys.cached_ram.icache, ...) the number of logic cells,
# their centroid and the 10-90% spread of their columns and rows. Works for nextpnr-ecp5 (BELs X<x>/Y<y>/...)
# and nextpnr-himbaechel's Gowin (X<x>Y<y>/...). Hierarchies come from cell names: flip-flops and RAMs are
# named after their registers and memories, LUTs after an arbitrary net, so their grouping is approximate.
import collections, json, re, statistics, sys
SUFFIX = r'_(TRELLIS|LUT[1-4]|PFUMX|L6MUX|CCU2|DP16KD|DPR16X4|DFF|ALU|MUX2|RAM16).*'
BRAM = ('DP16KD', 'DP', 'SP', 'SDP', 'DPB', 'SDPB', 'pROM')
def group(name):
    p = re.sub(SUFFIX, '', name).split('.')
    if p[:2] == ['sys', 'cpu']: return 'sys.cpu'
    if p[:2] == ['sys', 'cached_ram'] and len(p) > 2: return 'sys.cached_ram.' + p[2]
    return '.'.join(p[:2]) if len(p) > 1 else '(top)'
def logic(t): return t in ('TRELLIS_COMB', 'TRELLIS_FF', 'TRELLIS_RAMW', 'ALU', 'RAM16SDP4') or t.startswith(('DFF', 'LUT'))
def pct(v, q): v = sorted(v); return v[min(len(v) - 1, int(q * len(v)))]
if len(sys.argv) < 2: raise SystemExit('usage: place.py PLACED.json ...')
for f in sys.argv[1:]:
    cells = next(iter(json.load(open(f))['modules'].values()))['cells']
    print(f'== {f}')
    pos = collections.defaultdict(list); brams = []
    for name, c in cells.items():
        m = re.match(r'X(\d+)/?Y(\d+)/', c.get('attributes', {}).get('NEXTPNR_BEL', ''))
        if not m: continue
        xy = (int(m[1]), int(m[2]))
        if c['type'] in BRAM: brams.append((xy[1], xy[0], re.sub(r'_DP16KD.*|\$.*', '', name)))
        elif logic(c['type']): pos[group(name)].append(xy)
    print(' block RAMs (row, column, name):')
    for y, x, n in sorted(brams): print(f'   {y:3d} {x:3d}  {n}')
    print(' logic (20 cells or more): cells, centroid (x,y), columns 10-90%, rows 10-90%')
    for g, v in sorted(pos.items(), key=lambda kv: -len(kv[1])):
        if len(v) < 20: continue
        xs = [p[0] for p in v]; ys = [p[1] for p in v]
        print(f'   {g:28s} {len(v):5d}  ({statistics.mean(xs):5.1f},{statistics.mean(ys):5.1f})'
              f'  x {pct(xs, .1):3d}-{pct(xs, .9):3d}  y {pct(ys, .1):3d}-{pct(ys, .9):3d}')
