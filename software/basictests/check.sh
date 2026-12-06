#!/bin/bash
# check.sh [stdin] - OPC7 BASIC's tests (../basic.b; ../../doc/basic.md).
#
# Each prog.bas is a program, each session.txt lines typed at the prompt. With no argument, each is run
# by the interpreter built natively (cintsys, with cint/'s stand-ins for the system's headers: input
# from a file, no screen) and by Brandy (sbrandy, Matrix Brandy BASIC), and the outputs are compared:
# BBC BASIC's answers, not this BASIC's idea of them. The prompts and the echo of typed lines (lines
# starting with >) are left out of the comparison; ours-*.txt use what Brandy lacks (OLD) and aren't
# compared. Work files in build/.
#
# check.sh stdin writes ../basic.stdin: all of them typed in turn (each program after NEW, then RUN),
# then QUIT. ../../system/sysrun.sh basic runs that on the system's simulation and compares the output
# with ../basic.expected.
d=$(cd "$(dirname "$0")" && pwd); cd $d
if [ "$1" = stdin ]; then
  { for f in *.txt; do cat $f; done
    for f in *.bas; do echo NEW; cat $f; echo RUN; done
    echo QUIT; } > ../basic.stdin
  echo "check.sh: ../basic.stdin, $(wc -l < ../basic.stdin) lines"; exit 0
fi
mkdir -p build; cd build
ln -sf ../../${BASIC:-basic}.b basic.b; cp ../cint/*.h .   # BASIC=name: ../name.b instead
# every function of basic.b but start (libhdr's G1) a global in the native build (cint/basicplat.h): beyond Cintcode's +-32K
{ echo "GLOBAL {"; grep -oE '^(LET|AND) [a-z][a-z0-9_]*' basic.b | grep -v ' start$' | awk '{printf "  %s: ug + %d\n", $2, NR - 1}'; echo "}"; } > basicglobals.h
cintsys -c "bcpl basic.b to basic" > bcpl.log 2>&1 && [ -s basic ] || { cat bcpl.log; exit 1; }
# ours: the native interpreter on file f's lines (it reads basic.in), the banner and prompt lines left out
ours() { cp $1 basic.in; cintsys -c basic 2>&1 | tr -d '\r' | sed -e '1,/^Estimated/d' -e 's/^[0-9.]*> //' \
         | sed -e '1,2d' -e '/^>/d' -e '$d'; }
rc=0
for f in ../*.bas ../*.txt; do
  b=$(basename $f); b=${b%.*}
  [[ $b == ours-* ]] && continue
  if [[ $f == *.bas ]]; then
    timeout 60 sbrandy -quit $f 2>&1 | tr -d '\r' | sed '1{/^$/d}' > $b.brandy
    { echo NEW; cat $f; echo RUN; echo QUIT; } > $b.in
  else
    timeout 60 sbrandy < $f 2>&1 | tr -d '\r' | sed -e '1,/^Starting with/d' | sed '1{/^$/d}' > $b.brandy
    { cat $f; echo QUIT; } > $b.in
  fi
  ours $b.in > $b.ours
  if cmp -s $b.brandy $b.ours; then echo "PASS $b"; else echo "FAIL $b"; diff $b.brandy $b.ours | head -20; rc=1; fi
done
exit $rc
