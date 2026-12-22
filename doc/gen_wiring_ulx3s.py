#!/usr/bin/env python3
'''gen_wiring_ulx3s.py - the ULX3S's header J1 as wired for the colour display and PS/2, img/ulx3s-j1.svg, for
wiring-ulx3s.md (22/12/2026). Drawn as the board is seen: the silkscreen's marks (pwr, and the GP/GN pair numbers 0-6
and 7-13), the inner row (even pins, GN), the row along the board's edge (odd pins, GP). Run it after changing the
wiring: python3 gen_wiring_ulx3s.py. The drawing carries its own background, so it reads on GitHub's dark theme.
wiring-ulx3s.html is the same as a printable bench sheet.'''
import os

HERE = os.path.dirname(os.path.abspath(__file__))
# J1 pin -> (signal, colour); the pins as in ../synthesis/ulx3s/ulx3s_sys.lpf
USED = {5: ('G0', 'g'), 6: ('HS', 's'), 7: ('G1', 'g'), 8: ('VS', 's'), 9: ('G2', 'g'), 11: ('G3', 'g'),
        13: ('CLK', 'k'), 14: ('DATA', 'k'), 23: ('R0', 'r'), 24: ('B0', 'b'), 25: ('R1', 'r'), 26: ('B1', 'b'),
        27: ('R2', 'r'), 28: ('B2', 'b'), 29: ('R3', 'r'), 30: ('B3', 'b')}
COL = {'r': '#d0201b', 'g': '#14873a', 'b': '#1f4fd1', 's': '#222222', 'k': '#8a3ab8'}
BG, INK, MUTE, RULE, PWR, SILK, EDGE = '#ffffff', '#111111', '#5c5c58', '#c9c9c4', '#9a9a94', '#2f6b3a', '#1d5c2c'
FONT = "Inter, 'Helvetica Neue', Arial, sans-serif"

def label(p):                   # J1 pin -> its board label: odd pins GP, even GN; pairs 0-6 at 5-18, 7-13 at 23-36
    k = (p - 5) // 2 if p <= 18 else 7 + (p - 23) // 2
    return ('GP' if p % 2 else 'GN') + str(k)

def power(p):
    return p <= 4 or 19 <= p <= 22 or p >= 37

def main():
    L, cw, gap, ch = 96, 44, 4, 46            # label column, cell width, gap, cell height
    W = L + 20 * (cw + gap) + 16
    x = lambda c: L + c * (cw + gap)
    o = []
    t = lambda x, y, s, size=13, w=400, fill=INK, anchor='middle': o.append(
        f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="{size}" font-weight="{w}" fill="{fill}" text-anchor="{anchor}">{s}</text>')
    o.append('<defs><pattern id="h" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">'
             f'<rect width="8" height="8" fill="#fff"/><rect width="4" height="8" fill="#e4e4df"/></pattern></defs>')
    t(16, 30, 'ULX3S header J1: Pmod VGA and PS/2', 18, 700, anchor='start')
    y = 50                                    # the silkscreen
    t(L - 10, y + 16, 'silkscreen', 12, 400, MUTE, 'end')
    for c0, c1, s, f in [(0, 1, 'pwr', '#4d4d48'), (9, 10, 'pwr', '#4d4d48'), (18, 19, 'pwr', '#4d4d48')] + \
                        [(c, c, str(c - 2), SILK) for c in range(2, 9)] + [(c, c, str(c - 4), SILK) for c in range(11, 18)]:
        o.append(f'<rect x="{x(c0)}" y="{y}" width="{x(c1) + cw - x(c0)}" height="22" rx="4" fill="{f}"/>')
        t((x(c0) + x(c1) + cw) / 2, y + 16, s, 13, 700, '#fff')
    y += 30
    o.append(f'<line x1="{L}" y1="{y}" x2="{x(19) + cw}" y2="{y}" stroke="{RULE}" stroke-width="2" stroke-dasharray="5 4"/>')
    t((L + x(19) + cw) / 2, y + 14, 'away from the edge', 12, 400, MUTE)
    y += 22
    for name, pins in [('inner row', 'even, GN'), ('edge row', 'odd, GP')]:
        t(L - 10, y + 20, name, 12, 400, MUTE, 'end'); t(L - 10, y + 35, pins, 12, 400, MUTE, 'end')
        for c in range(20):
            p = 2 * c + (2 if name == 'inner row' else 1)
            if p in USED:
                s, k = USED[p]
                o.append(f'<rect x="{x(c) + 1}" y="{y + 1}" width="{cw - 2}" height="{ch - 2}" rx="6" fill="{COL[k]}"/>')
                t(x(c) + cw / 2, y + 21, p, 17, 700, '#fff'); t(x(c) + cw / 2, y + 37, s, 11, 400, '#fff')
            elif power(p):
                o.append(f'<rect x="{x(c) + 1}" y="{y + 1}" width="{cw - 2}" height="{ch - 2}" rx="6" fill="url(#h)" stroke="{PWR}" stroke-width="2"/>')
                t(x(c) + cw / 2, y + 21, p, 17, 700); t(x(c) + cw / 2, y + 37, 'pwr', 11)
            else:
                o.append(f'<rect x="{x(c) + 1}" y="{y + 1}" width="{cw - 2}" height="{ch - 2}" rx="6" fill="#fff" stroke="#e5e5e1" stroke-width="2"/>')
                t(x(c) + cw / 2, y + 21, p, 17, 700, '#aaaaaa'); t(x(c) + cw / 2, y + 37, label(p), 10, 400, '#aaaaaa')
        y += ch + 4
    o.append(f'<rect x="{L}" y="{y}" width="{x(19) + cw - L}" height="28" rx="6" fill="{EDGE}"/>')
    t((L + x(19) + cw) / 2, y + 19, 'board edge', 14, 600, '#fff')
    y += 46                                   # the key
    kx = L
    for s, f in [('red', COL['r']), ('green', COL['g']), ('blue', COL['b']), ('syncs', COL['s']), ('PS/2', COL['k']),
                 ('power: 3.3 V and GND as the silkscreen marks them, never 5 V', PWR), ('free (grey: the board label)', '#e5e5e1')]:
        o.append(f'<rect x="{kx}" y="{y - 11}" width="12" height="12" rx="3" fill="{f}"/>')
        t(kx + 18, y, s, 13, 400, MUTE, 'start'); kx += 34 + 6.4 * len(s)
    y += 24
    t(16, y, 'Coloured pins carry the signal named; the leads go to the Pmod VGA and the PS/2 socket as in wiring-ulx3s.md. '
             'Pins 31-36 are shared with the ESP32.', 12, 400, MUTE, 'start')
    H = y + 16
    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">',
           f'<rect width="100%" height="100%" rx="8" fill="{BG}"/>'] + o + ['</svg>']
    with open(os.path.join(HERE, 'img', 'ulx3s-j1.svg'), 'w') as f:
        f.write('\n'.join(svg) + '\n')

main()
