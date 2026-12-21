# region.py - nextpnr-himbaechel --pre-place script for build_sys.sh (REGION, 19/12/2026): keeps the CPU, both
# caches and the memory system in the top-left box of the GW2A-18, columns 1-36 and rows 1-31, which holds block
# RAM rows 9 and 27 (24 sites; the caches need 19), so the ROMs and frame buffers go elsewhere. Only flip-flops
# and RAMs are constrained: their names come from their registers and memories, while LUTs are named after
# arbitrary nets; the LUTs follow. At 81 MHz, 16 seeds (19/12/2026): a median of 86.4 MHz, the worst 82.7, all
# 16 meeting 81, against 83.9, 79.4 and 14 unconstrained; the best seeds are much the same (88.9 and 88.6).
# Since the delay mapping (20/12/2026) it makes no difference (README.md), so it is off by default: REGION=1 or both.
# A box of columns 1-30 (20 sites) could not be placed. BOX=x0,y0,x1,y1 sets the box.
import os
box = tuple(int(v) for v in os.environ.get('BOX', '1,1,36,31').split(','))
ctx.createRectangularRegion('core', *box)
core = ('sys.cpu.', 'sys.cached_ram.icache.', 'sys.cached_ram.dcache.', 'sys.cached_ram.mem.')
n = 0
for name, cell in ctx.cells:
    if name.startswith(core) and (cell.type.startswith('DFF') or cell.type in ('DP', 'SP', 'SDP', 'RAM16SDP4')):
        ctx.constrainCellToRegion(name, 'core'); n += 1
print('region core %s: %d cells' % (box, n), flush=True)
# The multiply and divide co-processor (20/12/2026) in a box of its own below, around the DSP row at 36
# (the other is row 18, in the core's box, where the unit's logic crowded the CPU's): its flip-flops and
# multipliers. MDCBOX as BOX.
mbox = tuple(int(v) for v in os.environ.get('MDCBOX', '1,32,36,45').split(','))
ctx.createRectangularRegion('mdc', *mbox)
n = 0
for name, cell in ctx.cells:
    if name.startswith('sys.mdc_on.') and (cell.type.startswith('DFF') or cell.type.startswith('MULT')):
        ctx.constrainCellToRegion(name, 'mdc'); n += 1
print('region mdc %s: %d cells' % (mbox, n), flush=True)
