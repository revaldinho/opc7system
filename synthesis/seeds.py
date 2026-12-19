#!/usr/bin/env python3
# seeds.py DIR [-c CLOCK] [-v] - compare the critical paths of nextpnr's runs in a build directory (19/12/2026).
# Reads DIR/pnr_s*.log (the ULX3S's and the Tang Nano's runs without a placement box) and DIR/pnr_r*.log (the
# Tang Nano's runs with region.py's box), and prints for each run: its Fmax for the clock, the path's logic and
# routing delays, its Manhattan length in tiles and bounding box, and where it starts and ends. Then, over all
# runs, how many pass through each hierarchy, and the start-end pairs.
# The clock is $glbnet$clk (nextpnr-ecp5) or clk (nextpnr-himbaechel), whichever the logs have; -c names
# another. -v adds each run's path as a list of tiles.
# Hierarchy names come from cell names: flip-flops and RAMs are named after their registers and memories,
# but LUTs after an arbitrary net, so a LUT may show up under a module it doesn't belong to.
import argparse, collections, glob, os, re
ap = argparse.ArgumentParser(description='compare the critical paths of nextpnr runs')
ap.add_argument('dir'); ap.add_argument('-c', '--clock'); ap.add_argument('-v', action='store_true')
a = ap.parse_args()
SUFFIX = r'_(TRELLIS|LUT[1-4]|PFUMX|L6MUX|CCU2|DP16KD|DPR16X4|DFF|ALU|MUX2|RAM16).*'
def hier(name):
    """(module path, signal) of a cell name: sys.cpu.ea_or_q_TRELLIS_FF_Q_27 -> (sys.cpu, ea_or_q)"""
    parts = re.sub(SUFFIX, '', name).split('.')
    mod = '.'.join(p for p in parts[:-1] if not p.startswith(('way[', 'tag_')))
    return mod, parts[-1]
logs = sorted(glob.glob(os.path.join(a.dir, 'pnr_[sr]*.log')),
              key=lambda f: (os.path.basename(f)[4], int(re.search(r'_[sr](\d+)', f)[1])))
rows = []; mods = collections.Counter(); pairs = collections.Counter()
for f in logs:
    run = re.search(r'pnr_([sr]\d+)\.log', f)[1]; t = open(f).read()
    clk = a.clock or ('$glbnet$clk' if "'$glbnet$clk'" in t else 'clk')
    fm = re.findall(r"Max frequency for clock +'" + re.escape(clk) + r"': ([\d.]+) MHz", t)
    i = t.rfind(f"Critical path report for clock '{clk}'")
    if i < 0 or not fm: continue
    blk = t[i:].split('\n\n')[0]
    tiles = []; cells = []
    for l in blk.splitlines():
        m = re.search(r'Net \S+ \((\d+),(\d+)\) -> \((\d+),(\d+)\)', l)
        if m:
            if not tiles: tiles.append((int(m[1]), int(m[2])))
            tiles.append((int(m[3]), int(m[4])))
        m = re.search(r'(clk-to-q|logic|setup) +[\d.]+ +[\d.]+ Source (\S+)', l)
        if m: cells.append(m[2])
    m = re.search(r'([\d.]+) ns logic, ([\d.]+) ns routing', blk)
    if not m or not cells: continue
    man = sum(abs(p[0] - q[0]) + abs(p[1] - q[1]) for p, q in zip(tiles, tiles[1:]))
    xs = [p[0] for p in tiles] or [0]; ys = [p[1] for p in tiles] or [0]
    rows.append((float(fm[-1]), run, float(m[1]), float(m[2]), man, (min(xs), min(ys), max(xs), max(ys)), cells[0], cells[-1], tiles))
    for mod in {hier(c)[0] for c in cells}: mods[mod] += 1
    pairs['%s.%s -> %s.%s' % (*hier(cells[0]), *hier(cells[-1]))] += 1
if not rows: raise SystemExit(f'no critical path reports in {a.dir}/pnr_[sr]*.log')
rows.sort(key=lambda r: -r[0])
print(f'{"MHz":>6} {"run":>4} {"logic":>6} {"route":>6} {"tiles":>5}  bbox (x0,y0,x1,y1)   start -> end')
for fm, run, lg, rt, man, bb, src, dst, tiles in rows:
    print(f'{fm:6.2f} {run:>4} {lg:6.2f} {rt:6.2f} {man:5d}  {str(bb):20s} {"%s.%s" % hier(src)} -> {"%s.%s" % hier(dst)}')
print(f'\nhierarchies on the path (runs of {len(rows)}):')
for mod, n in mods.most_common(): print(f'  {n:3d}  {mod}')
print('\nstart -> end:')
for k, n in pairs.most_common(): print(f'  {n:3d}  {k}')
if a.v:
    print()
    for fm, run, *_, tiles in rows: print(run, fm, ' '.join(f'{x},{y}' for x, y in tiles))
