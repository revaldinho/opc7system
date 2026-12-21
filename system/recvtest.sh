#!/bin/bash
# recvtest.sh - the CLI's recv command (software/cli.b) with sendfile.py's stream, on the simulation
# (08/12/2026): BOOT=1 ./sysrun.sh cli with STDIN made here, its output compared with
# ../software/recvtest.expected (expected/cli.vary: sizes differ with CG and as the programs change). The steps: a program received
# with one block's CRC spoiled (so sent again), then run; a text file with a space in its name, typed; a
# recv without a name; a stream that isn't sendfile.py's (refused);
# both files deleted. CG=1 as for sysrun.sh.
d=$(cd "$(dirname "$0")" && pwd); cd $d; w=$d/build/recvtest; mkdir -p $w
CODESTART=0x20000 IMAGE=1 CG= ./sysrun.sh hello > /dev/null || { echo "recvtest: hello failed"; exit 1; }
printf 'A note sent over the UART,\nwith a second line.\n' > $w/note.txt
python3 sendfile.py build/hello.at0x20000/hello.bin h2.bin --stream $w/s1 --bad 1 || exit 1
python3 sendfile.py $w/note.txt "a note.txt" --stream $w/s2 || exit 1
{ cat $w/s1; printf 'h2\n'; cat $w/s2; printf 'type "a note.txt"\nrecv\nrecv junk.txt\nXXXXXXXX'
  printf 'dir\ndel h2.bin\ndel "a note.txt"\nquit\n'; } > $w/stdin
BOOT=1 STDIN=$w/stdin ./sysrun.sh cli > /dev/null 2>&1
o=build/cli${CG:+.cg}.boot/prog.out
tr -s '\006' < $o > $w/prog.out        # each run of ACKs (a block's) as one: their number goes with the program's size
if python3 sysexp.py $w/prog.out ../software/recvtest.expected expected/cli.vary; then echo "PASS recvtest"
else echo "FAIL recvtest: diff $w/prog.out ../software/recvtest.expected"; exit 1; fi
