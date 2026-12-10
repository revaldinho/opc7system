#!/usr/bin/env python3
'''gen_diagram.py - the system's block diagram, img/block-diagram.svg, for README.md (this folder's page),
from the table below (10/12/2026; it was HTML boxes in opc7hsys_summary.html). Run it after changing the
table: python3 gen_diagram.py. The drawing carries its own background, so it reads on GitHub's dark theme.'''
import os, html, textwrap

HERE = os.path.dirname(os.path.abspath(__file__))
COLS = [('PROCESSOR', [
          ('opc7hpcpu', '4-stage pipeline. Separate instruction and data ports, each with its own wait input. A halt stops it until reset.', 'cpu')]),
        ('MEMORY (VDA)', [
          ('Boot ROM 0x00000-0x01FFF', '8K words, behind the caches: lines below 0x2000 are filled from it (without caches, two read ports). Holds the loader, the boot from the card, and the firmware behind the jump block (slots from 0x0800): kernel and tick, text, graphics, screen, keyboard, UART, console, I/O and SD card, with the font and key tables.', ''),
          ('I-cache, D-cache', '4K words each, 8-word lines filled by an SDRAM burst; one-cycle hits. The instruction cache is 2-way set associative, the data cache direct mapped. The data cache is write-through, with a 4-word write buffer that is emptied before any fill.', ''),
          ('RAM 0x02000-0xFFFFF', 'The in-package SDRAM (64 Mbit, 32 bits wide), at half the CPU\'s clock on a clock enable (one clock domain). Open-page: each bank keeps a row open. Programs start at 0x2000. The system\'s variables and the jump block\'s vectors are at 0xFFF00 upwards. Or 16K words of block RAM (BRAM=1).', '')]),
        ('I/O (VIO)', [
          ('UART 0x00-0x01', 'RX and TX, no handshaking. A break on RX (20 bit times low) resets the system into the loader.', ''),
          ('GPIO 0x10-0x12', '32 bits: input, output, direction.', ''),
          ('CPC-CPLINK 0x20-0x21', 'Byte link to an Amstrad CPC as terminal.', 'later'),
          ('Cache control 0x30', 'Invalidates the instruction cache (bit 0) and the data cache (bit 1).', ''),
          ('Display 0x40, 0x1000-0x7FFF', '512 x 256 monochrome frame in block RAM, VGA 1024 x 768 at 60 Hz through a Pmod VGA (in by default; VIDEO=0 leaves it out).', ''),
          ('Interrupts 0x50, timers 0x60', 'An interrupt controller for five sources on the CPU\'s int_b[0]; a cycle counter and two timers, timer 1 the ROM\'s 1 kHz tick (milliseconds).', ''),
          ('PS/2 keyboard 0x70', 'A receiver, interrupt source 4; the ROM decodes scan code set 2 (UK layout) into a key buffer.', ''),
          ('SD card 0x80', 'An SPI master for the board\'s microSD slot: about 400 kHz while the card starts, then 20 MHz.', '')])]
# the summary page's light palette
BG, PANEL, FG, MUTED, LINE, COPPER, MASK, PLAN = '#eef2ef', '#f8faf8', '#14231e', '#51635c', '#c9d5cf', '#a04e17', '#0f6b5c', '#6a7a74'
MONO = "'IBM Plex Mono', ui-monospace, Menlo, Consolas, monospace"

def main():
    colw, colx, gap, pad = [190, 300, 300], [20, 290, 650], 10, 10
    W = colx[-1] + colw[-1] + 20
    out, bottom, centres = [], {}, {}
    def box(x, y, w, title, text, kind):
        lines = textwrap.wrap(text, int((w - 2 * pad) / 6.3))
        h = 30 + 15 * len(lines) + 6
        dash = ' stroke-dasharray="5 4"' if kind == 'later' else ''
        out.append('<rect x="%d" y="%d" width="%d" height="%d" fill="%s" stroke="%s"%s/>' % (x, y, w, h, PANEL, PLAN if dash else LINE, dash))
        if kind == 'cpu':
            out.append('<rect x="%d" y="%d" width="%d" height="3" fill="%s"/>' % (x, y, w, MASK))
        out.append('<text x="%d" y="%d" font-family="%s" font-size="13" font-weight="500" fill="%s">%s</text>' % (x + pad, y + 20, MONO, PLAN if kind == 'later' else MASK, html.escape(title)))
        for k, l in enumerate(lines):
            out.append('<text x="%d" y="%d" font-family="Arial, Helvetica, sans-serif" font-size="11.5" fill="%s">%s</text>' % (x + pad, y + 38 + 15 * k, MUTED, html.escape(l)))
        return h
    for c, (label, boxes) in enumerate(COLS):
        out.append('<text x="%d" y="40" font-family="%s" font-size="11" letter-spacing="1" fill="%s">%s</text>' % (colx[c], MONO, COPPER, label))
        y = 52
        for title, text, kind in boxes:
            h = box(colx[c], y, colw[c], title, text, kind)
            centres.setdefault(c, []).append(y + h / 2)
            y += h + gap
        bottom[c] = y
    H = max(bottom.values()) + 12
    # the buses: vda from the CPU to the memory column; vio down beside the CPU, under the memory column
    cpu_r, yc, bus = colx[0] + colw[0], centres[0][0], []
    for c in (1, 2):
        bx = colx[c] - 12
        if c == 1:
            yj = yc - 12
            bus.append('<path d="M%d %d H%d" stroke="%s" stroke-width="2" fill="none"/>' % (cpu_r, yj, bx, FG))
            bus.append('<text x="%d" y="%d" font-family="%s" font-size="11" fill="%s">vda</text>' % (cpu_r + 8, yj - 4, MONO, COPPER))
        else:
            yj = bottom[1] + 8
            bus.append('<path d="M%d %d H%d V%d H%d" stroke="%s" stroke-width="2" fill="none"/>' % (cpu_r, yc + 12, cpu_r + 26, yj, bx, FG))
            bus.append('<text x="%d" y="%d" font-family="%s" font-size="11" fill="%s">vio</text>' % (cpu_r + 4, yc + 26, MONO, COPPER))
        bus.append('<path d="M%d %d V%d" stroke="%s" stroke-width="2" fill="none"/>' % (bx, min(centres[c] + [yj]), max(centres[c] + [yj]), FG))
        for y in centres[c]:
            bus.append('<path d="M%d %d H%d" stroke="%s" stroke-width="2" fill="none"/><polygon points="%d,%d %d,%d %d,%d" fill="%s"/>'
                       % (bx, y, colx[c] - 6, FG, colx[c] - 6, y - 4, colx[c], y, colx[c] - 6, y + 4, FG))
    head = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">' % (W, H, W, H),
            '<rect width="100%%" height="100%%" rx="8" fill="%s"/>' % BG,
            '<text x="20" y="22" font-family="%s" font-size="14" font-weight="600" fill="%s">OPC7 FPGA system (opc7hsys)</text>' % (MONO, FG)]
    os.makedirs(os.path.join(HERE, 'img'), exist_ok=True)
    open(os.path.join(HERE, 'img', 'block-diagram.svg'), 'w').write('\n'.join(head + bus + out + ['</svg>']) + '\n')
    print('gen_diagram.py: img/block-diagram.svg')

main()
