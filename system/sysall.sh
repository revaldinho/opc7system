#!/bin/bash
# sysall.sh - run every claude-tests and bcpltests program on the system simulation (sysrun.sh), JOBS at
# a time (default 10), and print one line each and a summary. Left out: flt (floating point, which
# sial2opc rejects), jge0m_mlab_nop (a SIAL fragment for sial-check, not a program) and the big sorts
# (heapqsort, heapsort, nqsort, pesort), which run for hours in simulation.
# The environment goes to sysrun.sh (CG, SDRAM, UNCACHED, RATIO, MHZ, CAP_T, SIM, ...): each mode has its own
# result files, build/all<mode>.txt and build/<prog><mode>.run.
d=$(cd "$(dirname "$0")" && pwd); cd $d; mkdir -p build
m=${CG:+.cg}${LOAD:+.load}${SDRAM:+.sdram}${UNCACHED:+.nc}${RATIO:+.r$RATIO}${MHZ:+.${MHZ}m}${VIDEO:+.vid}${TICK_KHZ:+.t$TICK_KHZ}${ICWAYS:+.iw$ICWAYS}${DCWAYS:+.dw$DCWAYS}${ICHASH:+.ih}${DCHASH:+.dh}${SIM:+.$SIM}
[ "$SIM" = verilator ] && m=${m%.verilator}   # the default
SKIP=" bcpllib sial-check flt jge0m_mlab_nop heapqsort heapsort nqsort pesort "
T=$(for f in ../opc/opc7/claude-tests/*.sial ../opc/opc7/bcpltests/*.sial; do b=$(basename $f .sial); [[ "$SKIP" == *" $b "* ]] || echo $b; done | sort -u)
echo $T | tr ' ' '\n' | xargs -P ${JOBS:-10} -I{} sh -c "./sysrun.sh {} > build/{}$m.run 2>&1; tail -1 build/{}$m.run" > build/all$m.txt
n=$(echo $T | wc -w); p=$(grep -c '^PASS' build/all$m.txt)
grep -v '^PASS' build/all$m.txt
echo "sysall: $p of $n programs pass"; [ $p = $n ]
