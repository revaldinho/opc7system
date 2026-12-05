#!/bin/bash
# mkcard.sh [dir] - the files for an SD card with the CLI (04/12/2026, ../doc/storage.md section 5), in dir
# (default build/card): CLI.BIN (software/cli.b, at 0x1000) and programs built for 0x20000, to run from
# it by name. Copy dir's files to the card's root. CG=1 builds them with the system's own compiler.
d=$(cd "$(dirname "$0")" && pwd); out=${1:-$d/build/card}
PROGS="hello sortdemo viddemo sphere7 kochcurve dragoncurves screenspeed sddir kbtest basic"
mkdir -p $out
IMAGE=1 ./sysrun.sh cli > /dev/null || { echo "mkcard.sh: cli failed"; exit 1; }
cp $d/build/cli${CG:+.cg}/cli.bin $out/CLI.BIN
for p in $PROGS; do
  CODESTART=0x20000 IMAGE=1 ./sysrun.sh $p > /dev/null || { echo "mkcard.sh: $p failed"; exit 1; }
  cp $d/build/$p${CG:+.cg}.at0x20000/$p.bin $out/$(echo $p | tr a-z A-Z).BIN
done
ls -l $out | awk 'NR > 1 {print "  " $9, $5}'
echo "mkcard.sh: copy $out's files to the card's root"
