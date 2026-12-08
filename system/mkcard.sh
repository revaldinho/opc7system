#!/bin/bash
# mkcard.sh [dir] - the files for an SD card with the CLI (04/12/2026, ../doc/storage.md section 5), in dir
# (default build/card): CLI.BIN (software/cli.b, at 0x2000) and programs built for 0x20000, to run from
# it by name. Copy dir's files to the card's root. CG=1 builds them with the system's own compiler.
# SIAL/ and CG/ hold the programs built both ways, for comparisons (05/12/2026): at the CLI,
# sial/basic or cg/basic (a name with a directory isn't looked for in the root). BASIC programs kept
# outside the repository, in ../../extras (EXTRAS), are copied to the root too when they are there
# (08/12/2026): the BBC Literacy Project's 3D plot.
d=$(cd "$(dirname "$0")" && pwd); out=${1:-$d/build/card}
PROGS="hello sortdemo viddemo sphere7 kochcurve dragoncurves screenspeed sddir kbtest basic"
mkdir -p $out
IMAGE=1 ./sysrun.sh cli > /dev/null || { echo "mkcard.sh: cli failed"; exit 1; }
cp $d/build/cli${CG:+.cg}/cli.bin $out/CLI.BIN
mkdir -p $out/SIAL $out/CG; root=SIAL; [ -n "$CG" ] && root=CG
for p in $PROGS; do
  P=$(echo $p | tr a-z A-Z).BIN
  CODESTART=0x20000 IMAGE=1 CG= ./sysrun.sh $p > /dev/null || { echo "mkcard.sh: $p failed"; exit 1; }
  cp $d/build/$p.at0x20000/$p.bin $out/SIAL/$P
  CODESTART=0x20000 IMAGE=1 CG=1 ./sysrun.sh $p > /dev/null || { echo "mkcard.sh: $p (CG) failed"; exit 1; }
  cp $d/build/$p.cg.at0x20000/$p.bin $out/CG/$P
  cp $out/$root/$P $out/$P                            # the root: the route CG chooses
done
extras=${EXTRAS:-$d/../../extras}
for f in BBCLiteracy/3d.bas; do                     # (not the repository's: copied if present)
  if [ -e $extras/$f ]; then cp $extras/$f $out/; else echo "mkcard.sh: no $extras/$f, left out"; fi
done
( cd $out; ls -l *.BIN *.bas SIAL CG 2>/dev/null | awk '/:$/ {print} /^-/ {print "  " $9, $5}' )
echo "mkcard.sh: copy $out's files to the card's root"
