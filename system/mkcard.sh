#!/bin/bash
# mkcard.sh [dir] - the files for an SD card with the CLI (04/12/2026, ../doc/storage.md section 5), in dir
# (default build/card): CLI.BIN (software/cli.b, at 0x2000) and programs built for 0x20000, to run from
# it by name. Copy dir's files to the card's root. CG=1 builds them with the system's own compiler.
# SIAL/ and CG/ hold the programs built both ways, for comparisons (05/12/2026): at the CLI,
# sial/basic or cg/basic (a name with a directory isn't looked for in the root). BASIC programs too
# (08/12/2026): the demos (software/basicdemos), the PCW benchmarks (software/basictests/PCW, in PCW/), and
# those kept outside the repository, in ../../extras (EXTRAS), when they are there: ClockSP5, the StarDot
# benchmarks (RSelpBM's one-colour version), the BBC Literacy Project's 3D plot, and Examples/ (09/12/2026);
# and in BBC/, other BBC BASIC programs, tokenised or text: BBC-BASIC-examples/ (BBC BASIC for Z80 under
# CP/M), AgonLight/ (the Agon's demos) and BBC-BASIC-jgh/ (BBC Micro ones), as they are (11/12/2026).
# BBC/ is emptied first, so it holds just what those folders have now (12/12/2026).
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
cp $d/../software/basicdemos/shapes.bas $out/SHAPES.BAS
sed 's/^10MODE 4$/10MODE 0/' $d/../software/basicdemos/sphere.bas > $out/SPHERE.BAS   # (mode 0 the only one here)
mkdir -p $out/PCW
cp $d/../software/basictests/PCW/bmark*.bas $out/PCW/
extras=${EXTRAS:-$d/../../extras}
for f in ClockSP5/ClockSP5.bas:CLOCKSP5.BAS StarDotBMs/RStextBM.bas:RSTEXTBM.BAS \
         StarDotBMs/RSelpBM-mono.bas:RSELPBM.BAS BBCLiteracy/3d.bas:3d.bas \
         Examples/enigma.bas:enigma.bas Examples/pi-spigot.bas:pi-spigot.bas \
	 Examples/invaders.bas:invaders.bas Examples/terrain.bas:terrain.bas; do   # (not the repository's)
  if [ -e $extras/${f%%:*} ]; then cp $extras/${f%%:*} $out/${f#*:}; else echo "mkcard.sh: no $extras/${f%%:*}, left out"; fi
done
rm -rf "$out/BBC"; mkdir -p "$out/BBC"
for g in BBC-BASIC-examples BBC-BASIC-console-edition AgonLight BBC-BASIC-jgh; do
  if [ -d $extras/$g ]; then cp -r $extras/$g/* $out/BBC/; else echo "mkcard.sh: no $extras/$g, left out"; fi
done
( cd $out; ls -l *.BIN *.BAS *.bas SIAL CG PCW BBC 2>/dev/null | awk '/:$/ {print} /^-/ {print "  " $9, $5}' )
echo "mkcard.sh: copy $out's files to the card's root"
