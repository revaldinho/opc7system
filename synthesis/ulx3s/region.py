# region.py - nextpnr-ecp5 --pre-place script (build_sys.sh, REGION, on by default since 19/12/2026): keeps the CPU,
# both caches and the memory system in one box between block RAM rows 22 and 46 (inclusive, so the caches'
# block RAMs sit beside their logic), and the boot ROM, the I/O ROM and the frame buffers to its left, out of
# its way. Only flip-flops and RAMs are constrained: in the flat netlist their names come from their
# registers and memories, so they are reliable, while LUTs are named after arbitrary nets; the LUTs follow.
# At 60 MHz with the SD card (16 seeds, 19/12/2026): a median of 61.3 MHz and 14 seeds meeting 60, against
# 59.4 and 5 unconstrained; the far region alone gave 60.5 and 10. BOX=x0,y0,x1,y1 sets the box (it must
# include rows 22 and 46: the caches' block RAMs have no other sites inside it). The box starts at column 76
# since the 8K caches (19/12/2026): their 35 block RAMs need its 38 sites (84 to 122 has 32).
import os
box = tuple(int(v) for v in os.environ.get('BOX', '76,22,122,46').split(','))
ctx.createRectangularRegion('core', *box)
ctx.createRectangularRegion('far', 0, 0, box[0] - 1, 95)
core = ('sys.cpu.', 'sys.cached_ram.icache.', 'sys.cached_ram.dcache.', 'sys.cached_ram.mem.')
far = ('sys.rom.', 'sys.iorom.', 'sys.video.vid.fr')
n = m = 0
for name, cell in ctx.cells:
    if name.startswith(core) and cell.type in ('TRELLIS_FF', 'DP16KD', 'TRELLIS_RAMW'):
        ctx.constrainCellToRegion(name, 'core'); n += 1
    elif cell.type == 'DP16KD' and name.startswith(far):
        ctx.constrainCellToRegion(name, 'far'); m += 1
print('region core %s: %d cells; far: %d block RAMs' % (box, n, m))
