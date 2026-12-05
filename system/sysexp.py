#!/usr/bin/env python3
'''sysexp.py out expected [vary] - compare a program's output with what is expected of it, as sysrun.sh
and sysboard.sh (through sysload.py) do: CR dropped from both, and in the lines that match one of
vary's patterns (Python regular expressions, one a line; # starts a comment) every number counts as
the same (with the spaces before it, so that right-aligned columns of numbers do too), so a program's timings (which depend on the clock) don't fail it. Exit status 0 if the same.

The expected output is the program's <prog>.expected if there is one, else its <prog>.emu.stdout
(the emulator's, from the Tube platform); for this system's answers where they differ (sys(Sys_platform)
is 0x0700 here, and sys(Sys_cputime) counts the 1 kHz tick), expected/<prog>.expected comes first
and expected/<prog>.vary gives the patterns (sysrun.sh and sysboard.sh choose them so).
'''
import re, sys

def patterns(f):
    if not f:
        return []
    return [re.compile(l.strip().encode()) for l in open(f) if l.strip() and not l.startswith('#')]

def norm(b, pats):
    lines = b.replace(b'\r', b'').split(b'\n')
    return [re.sub(rb' *[0-9]+', b'#', l) if any(p.search(l) for p in pats) else l for l in lines]

def same(out, exp, vary=None):
    pats = patterns(vary)
    return norm(out, pats) == norm(exp, pats)

if __name__ == '__main__':
    a = sys.argv[1:]
    sys.exit(0 if same(open(a[0], 'rb').read(), open(a[1], 'rb').read(), a[2] if len(a) > 2 else None) else 1)
