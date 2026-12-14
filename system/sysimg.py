#!/usr/bin/env python3
'''
sysimg.py - split an OPC7 program image for the OPC7 system (opc7hsys.v)

  sysimg.py prog.hex rom.hex ram.hex [ram_aw] [--rom loader.hex]

prog.hex is opc7asm.py output ($readmemh format: '@addr' sets the word address, then hex words).
Words below 0x2000 go to rom.hex (8192 words, the boot ROM); the rest to ram.hex, at their address
modulo 2**ram_aw (default 20: the whole space), as the system's RAM repeats through the space.
Fails if two words land on the same RAM word or the program doesn't fit.

With --rom, the boot ROM is taken from loader.hex instead (the boot loader with the firmware, as
sysrun.sh builds it) and the program gives only the RAM. The program's own words below 0x2000 (any
it was assembled with: since the jump block, only sial2opc.py's reset stub at 0, which the loader
replaces) must then agree with the loader's, apart from that stub. If the loader's
listing (loader.lst beside loader.hex, opc7asm.py's) is there, no ROM word may be assembled twice:
the ROM's parts are placed by ORG, and the assembler doesn't notice one running into the next.

The firmware's tables (14/12/2026) are assembled at TBL (0xF0000, opc7sys_defs.s), in no memory: the
words there, from loader.hex (or prog.hex without --rom), go to iorom.hex beside rom.hex (IOROM_WORDS,
1024 words: the table ROM in I/O space, which the loader copies to RAM from 0), not to the RAM. With the
listing, the font's label must be at TBL + FONT, the RAM address programs are given.
'''
import os, re, sys

def overlaps(lst):
    '''the addresses opc7asm.py's listing lst gives more than one word, with the lines that do'''
    seen, bad = {}, []
    for line in open(lst):
        m = re.match(r'([0-9a-f]{8})  ((?:[0-9a-f]{8} )*[0-9a-f]{8})(?:\s|$)', line)
        if not m:
            continue
        a = int(m.group(1), 16)
        for i in range(len(m.group(2).split())):
            if a + i in seen:
                bad.append((a + i, seen[a + i], line.strip()))
            seen[a + i] = line.strip()
    return bad

def read_hex(f):
    '''{address: word} for the non-zero words of a $readmemh image'''
    words, adr = {}, 0
    for x in open(f).read().split():
        if x[0] == '@':
            adr = int(x[1:], 16)
            continue
        w = int(x, 16) & 0xFFFFFFFF
        if w:
            words[adr] = w
        adr += 1
    return words

TBL, IOROM_WORDS, FONT = 0xF0000, 1024, 0x00000     # as opc7sys_defs.s

def tables(words, name):
    '''take the words at TBL out of words (in place): the table ROM's image, IOROM_WORDS words'''
    iorom = [0] * IOROM_WORDS
    for adr in [a for a in words if TBL <= a < TBL + 0x10000]:
        if adr >= TBL + IOROM_WORDS:
            sys.exit('sysimg.py: %s\'s tables run past the table ROM (%d words), to 0x%05x' % (name, IOROM_WORDS, adr))
        iorom[adr - TBL] = words.pop(adr)
    return iorom

def symbol(lst, name):
    '''name's value in opc7asm.py's listing lst (its symbol table), or None'''
    for line in open(lst):
        m = re.match(r'(\w+)\s+0x([0-9A-F]{8}) \(', line)
        if m and m.group(1) == name:
            return int(m.group(2), 16)
    return None

def main():
    args = sys.argv[1:]
    loader = None
    if '--rom' in args:
        i = args.index('--rom')
        loader = args[i + 1]
        del args[i:i + 2]
    if len(args) < 3:
        sys.exit(__doc__)
    src, romf, ramf = args[0:3]
    aw = int(args[3]) if len(args) > 3 else 20
    prog = read_hex(src)
    iorom = tables(prog, src)
    rom, ram = [0] * 8192, {}
    for adr, w in sorted(prog.items()):
        if adr < 0x2000:
            rom[adr] = w
        else:
            i = adr & ((1 << aw) - 1)
            if i < 0x2000:
                sys.exit('sysimg.py: word at 0x%05x lands under the ROM in a %d word RAM' % (adr, 1 << aw))
            if i in ram and ram[i] != w:
                sys.exit('sysimg.py: words at 0x%05x and another address share RAM word 0x%05x' % (adr, i))
            ram[i] = w
    if loader:
        lst = os.path.splitext(loader)[0] + '.lst'
        if os.path.exists(lst):
            bad = overlaps(lst)
            if bad:
                sys.exit('sysimg.py: %s: 0x%05x is assembled twice:\n  %s\n  %s' % ((lst,) + bad[0]))
            font = symbol(lst, 'font')
            if font is not None and font != TBL + FONT:
                sys.exit('sysimg.py: %s: the font is at 0x%05x, not TBL + FONT (0x%05x)' % (lst, font, TBL + FONT))
        lrom = [0] * 8192
        lwords = read_hex(loader)
        iorom = tables(lwords, loader)
        for adr, w in lwords.items():
            if adr >= 0x2000:
                sys.exit('sysimg.py: %s has a word at 0x%05x, beyond the ROM' % (loader, adr))
            lrom[adr] = w
        # the reset stub sial2opc.py puts at 0 (lmov r14 / mov pc to 0x2000) is replaced by the loader
        bad = [a for a in range(0x10, 0x2000) if rom[a] and rom[a] != lrom[a]]
        if bad:
            sys.exit('sysimg.py: the program\'s ROM words differ from %s\'s, first at 0x%03x: assemble it with '
                     'the same firmware' % (loader, bad[0]))
        rom = lrom
    with open(romf, 'w') as f:
        f.write('\n'.join('%08x' % w for w in rom) + '\n')
    with open(os.path.join(os.path.dirname(romf), 'iorom.hex'), 'w') as f:
        f.write('\n'.join('%08x' % w for w in iorom) + '\n')
    with open(ramf, 'w') as f:
        last = None
        for i in sorted(ram):
            if i != last:
                f.write('@%05x\n' % i)
            f.write('%08x\n' % ram[i])
            last = i + 1
    used = max(a for a in range(8192) if rom[a]) if any(rom) else 0
    tused = max((a + 1 for a in range(IOROM_WORDS) if iorom[a]), default=0)
    print('sysimg.py: ROM to 0x%03x%s, tables %d words, RAM %d words (0x%05x-0x%05x)' % (used, ' (the loader)' if loader else '',
          tused, len(ram), min(ram, default=0), max(ram, default=0)))

main()
