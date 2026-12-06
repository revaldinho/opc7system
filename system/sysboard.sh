#!/bin/bash
# sysboard.sh [prog...] - run programs on the board through the boot loader (sysload.py), one at a
# time, and check each one's output as sysrun.sh does (expected/<prog>.expected, <prog>.expected or
# <prog>.emu.stdout, with expected/<prog>.vary), and with its .stdin sent to it. The images, build/<prog>/<prog>.hex,
# are brought up to date first by the Makefile here (make images: sysrun.sh IMAGE=1 for any older than its
# sources); with no arguments, every program the Makefile knows (make list). A program whose image doesn't fit the
# board's RAM is skipped. PORT (default /dev/ttyUSB1), RAM_AW (default 20, the Tang Nano 20K's SDRAM
# system; 14 for its block RAM one) and TIMEOUT (seconds a run may take in all, default 600; 2400 for basic, whose tests take longer), IDLE (seconds of quiet that end a run, default 30: from the
# uncached SDRAM, heapqsort's sorts run silently for longer than 15 s) are passed on. The board must
# have the loader bitstream (../synthesis/tangnano20k/build_sys.sh loader). Results: build/board.txt.
# CG=1 runs the programs compiled by ../compiler instead (build/<prog>.cg/<prog>.hex, made by the
# Makefile's CG rules): results in build/board.cg.txt.
d=$(cd "$(dirname "$0")" && pwd); opc=$(cd $d/../opc && pwd); cd $d
c=${CG:+.cg}; bt=build/board$c.txt
progs="$*"
[ -n "$progs" ] || progs=$(make -s -C $d list)
make -s -C $d $(for p in $progs; do echo build/$p$c/$p.hex; done) || exit 1      # the images up to date
: > $bt
for p in $progs; do
  src=; for s in $opc/opc7/claude-tests $opc/opc7/bcpltests; do [ -e $s/$p.sial ] && src=$s && break; done   # as sysrun.sh
  [ -n "$c" ] && [ -z "$src" ] && for s in $opc/opc7/claude-tests $opc/opc7/bcpltests; do [ -e $s/$p.b ] && src=$s && break; done
  [ -e $d/../software/$p.b ] || [ -e $d/../software/$p.s ] && src=$(cd $d/../software && pwd)   # as sysrun.sh
  exp=$d/expected/$p.expected; [ -e $exp ] || exp=$src/$p.expected; [ -e $exp ] || exp=$src/$p.emu.stdout
  vary=; [ -e $d/expected/$p.vary ] && vary="--vary $d/expected/$p.vary"
  [ -n "$src" ] && [ -e $exp ] && [ -e build/$p$c/$p.hex ] || { echo "SKIP $p: no image or expected output" | tee -a $bt; continue; }
  [ -e $src/$p.ps2 ] && { echo "SKIP $p: its input is typed on the PS/2 keyboard ($p.ps2 in simulation)" | tee -a $bt; continue; }
  [ -e $d/expected/$p.noboard ] && { echo "SKIP $p: $(head -1 $d/expected/$p.noboard)" | tee -a $bt; continue; }
  st=; [ -e $src/$p.stdin ] && st="--stdin $src/$p.stdin"
  r=$(python3 $d/sysload.py build/$p$c/$p.hex --port ${PORT:-/dev/ttyUSB1} --ram-aw ${RAM_AW:-20} --idle ${IDLE:-30} --timeout ${TIMEOUT:-$([ $p = basic ] && echo 2400 || echo 600)} \
      --expect $exp $vary --out build/$p$c/board.out $st 2>&1)
  case "$r" in
    *PASS*) echo "PASS $p" ;;
    *"beyond a"*) echo "SKIP $p: ${r##*: }" ;;
    *) echo "FAIL $p: $(echo "$r" | tail -1)" ;;
  esac | tee -a $bt
done
n=$(grep -c . $bt); np=$(grep -c '^PASS' $bt); ns=$(grep -c '^SKIP' $bt)
echo "sysboard: $np pass, $((n - np - ns)) fail, $ns skipped (of $n)"
[ $np = $((n - ns)) ]
