#!/bin/bash
# colbasic.sh - BASIC's MODE, COLOUR, GCOL, VDU 19 and 20 and POINT on the ULX3S's colour display
# (22/12/2026; ../doc/basic.md, ../doc/colour.md): VIDEO=2 ./sysrun.sh basic with ../software/colbasic.stdin
# typed, its output compared with ../software/colbasic.expected. Each mode's pixel size (in BBC units, found
# by POINT) and its colours, actions in modes with fewer colours than the display's, the palette, the text's
# colours. CG=1 as for sysrun.sh.
d=$(cd "$(dirname "$0")" && pwd); cd $d; w=$d/build/colbasic; mkdir -p $w
STDIN=$d/../software/colbasic.stdin VIDEO=2 ./sysrun.sh basic > /dev/null 2>&1
o=build/basic${CG:+.cg}.vid2/prog.out
cp $o $w/prog.out
if cmp -s $o ../software/colbasic.expected; then echo "PASS colbasic"
else echo "FAIL colbasic: diff $w/prog.out ../software/colbasic.expected"; exit 1; fi
