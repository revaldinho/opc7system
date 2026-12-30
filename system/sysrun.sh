#!/bin/bash
# sysrun.sh prog [ram_aw] - build a BCPL program (or an assembler one, ../software/<prog>.s) for the OPC7
# system and run it on sys_tb.v. VIDEO=1 includes the display (VMODE=0: its 800 x 600 mode); VIDEO=2 the ULX3S's colour one.
# prog is a name in ../software, opc7/claude-tests or opc7/bcpltests, ../software first (its
# .sial, with that directory's bcpllib.sial, or the claude-tests one if it has none). ../software's
# .sial files are made from their .b by its Makefile (cintsys), here, when they are out of date. The
# program is assembled with opc7sys_defs.s and opc7sys_slots.s (the system's ports and the jump block's
# calls) in place of opc7_rom.s, and its syslib is opc7_syslib.s with this system's platform part,
# opc7sys_plat.s (not the Tube's). The boot ROM is the boot loader with the firmware (opc7sys_loader.s,
# opc7sys_rom.s, opc7sys_screen.s, the jump block opc7sys_jump.s and the font; built here as loader.hex); sysimg.py puts the program's words
# from 0x1000 up in the RAM image (ram_aw: the RAM size the image is checked against, default 20), and
# the run starts with the loader's g command, then the program's .stdin if it has one. With LOAD=1 the
# RAM starts empty and the program is loaded through the loader instead: the commands sysload.py
# --text gives (zero, records, sum), then g. Work files: build/<prog>/ (with LOAD, build/<prog>.load/).
# The UART output (uart.out),
# after the loader's echo of the last g (the last run), is compared (sysexp.py) with expected/<prog>.expected
# (this system's answer, where it isn't the Tube's) or <prog>.expected if there is one, else with
# <prog>.emu.stdout; with expected/<prog>.vary, the numbers in the lines it matches aren't compared. TIMEOUT seconds (default 3600; basic and cli: 7000, and +maxcycles=600M) stops the simulation. SIMARGS are passed to the
# simulation (e.g. SIMARGS=+resets=2, +break_at=N, or +pcsample=N for a profile with pcprof.py: see sys_tb.v). With SDRAM=1 the system's RAM is the
# SDRAM (sdram_ctrl.v, with the model sdram_model.v), in build/<prog>.sdram/; with RATIO=2 too, the CPU
# (SDW=16 CAP_NEG=1 MHZ=50: the ULX3S's 16 bit part, 17/12/2026; WB=8: an 8 word write buffer, as the ULX3S's)
# (ICAW=13 DCAW=13: the caches' sizes as 2**AW words, default 12)
# runs at twice the SDRAM's clock (with UNCACHED=1 too, no caches: build/<prog>.sdram.nc...); (build/<prog>.sdram.r2/); MHZ (the system clock) and CAP_T (the read
# capture, in system cycles) as in the board build: MHZ=81 RATIO=2 CAP_T=5 is the Tang Nano's default.
# ICWAYS=1 makes the instruction cache direct mapped, as before 05/12/2026 (default 2-way): build/<prog>...iw1/.
# DCWAYS=2 makes the data cache 2-way (default direct mapped): build/<prog>...dw2/. ICHASH=1 and DCHASH=1 hash
# each cache's sets (opc7_cache.v HASH, an experiment, 08/12/2026): build/<prog>...ih.dh/.
# BOOT=1 boots the program from the SD card instead (04/12/2026): its program file (mkbin.py, made for
# every program as build/.../<prog>.bin) is CLI.BIN on a card image of the run's own, the RAM starts
# empty and no g is sent; its output is what follows the ROM's "boot: CLI.BIN". A <prog>.sdfiles beside
# the program lists more files for that card: "NAME prog addr" puts prog, built for addr, there as NAME
# (the CLI's tests). HEAPSTART gives sial2opc.py --heapstart (the CLI's heap, below 0x20000). BOOT=badsum spoils the
# file's checksum: the ROM must refuse it.
# STDIN=file is typed in place of the program's .stdin (the output then won't match its expected).
# SIM=icarus simulates with Icarus instead of Verilator (see below). IMAGE=1 builds the image and stops.
# CG=1 compiles BCPL with the system's own compiler (../compiler: bcplcgopc7.b, the scheduler and its
# bcpllib) instead of the SIAL route, from the .b sources (../software's streams.b and devices.b too);
# its work files are in build/<prog>.cg... . CODESTART (hex, e.g. 0x20000) builds the program for that
# address (sial2opc.py --codestart; the loader's g then starts it there): build/<prog>.at<addr>... .
p=$1; aw=${2:-20}
[ "$SIM" = verilator ] && SIM=     # the default
d=$(cd "$(dirname "$0")" && pwd); opc=$(cd $d/../opc && pwd)   # the OPC repository (the submodule opc/)
# MDC=0: multiply and divide in software (opc/bcpl/opc7_muldiv.s), not the co-processor
# (firmware/opc7sys_muldiv.s, 20/12/2026): build/<prog>...nomdc/; the simulated system has no unit either (21/12/2026)
muldiv=$( [ "${MDC:-1}" = 0 ] && echo $opc/bcpl/opc7_muldiv.s || echo $d/firmware/opc7sys_muldiv.s )
nomdc=$( [ "${MDC:-1}" = 0 ] && echo .nomdc )
sw=$(cd $d/../software && pwd)
# the program's directory: the one with its .sial; with CG, where there is none, the first with its
# .b (claude-tests has copies of some bcpltests programs it doesn't build, with other expected output)
for s in $opc/opc7/claude-tests $opc/opc7/bcpltests; do [ -e $s/$p.sial ] && src=$s && break; done
[ -n "$CG" ] && [ -z "$src" ] && for s in $opc/opc7/claude-tests $opc/opc7/bcpltests; do [ -e $s/$p.b ] && src=$s && break; done
[ -e $sw/$p.b ] && src=$sw                              # ../software's BCPL: its .sial is made here
[ -e $sw/$p.s ] && src=$sw                              # an assembler program
[ -n "$src" ] || { echo "no $p.b or $p.s in software, nor $p.sial in claude-tests or bcpltests"; exit 2; }
mods=; grep -qs '^GET "opc7sys"' $src/$p.b && mods="-f $src/streams.sial -f $src/devices.sial -f $src/fat.sial"   # ../software's streams
heap=; [ -n "$mods" ] && heap="-f $src/heap.sial"      # and its getvec and freevec (heap.b), after the library's
# assembler modules a BCPL program asks for, with a line "// sysrun-asm: name" (21/12/2026): firmware/name.s, and
# its entries for the compiler's calling convention, firmware/name_cg.s or name_sial.s
asmmods=; for m in $(sed -n 's,^// sysrun-asm: *,,p' $src/$p.b 2>/dev/null); do
  asmmods="$asmmods -a $d/firmware/${m}_$([ -n "$CG" ] && echo cg || echo sial).s -s $d/firmware/$m.s"; done
if [ -z "$CG" ] && [ $src = $sw ] && [ -e $sw/$p.b ]; then   # ../software's .sial files aren't kept in git: make them
  ( flock 9; make -s -C $sw $p.sial ${mods:+streams.sial devices.sial fat.sial heap.sial} > $d/build/make.log 2>&1 ) 9> $d/build/make.lock \
    || { cat $d/build/make.log; exit 1; }
fi
lib=$src/bcpllib.sial; [ -e $lib ] || lib=$opc/opc7/claude-tests/bcpllib.sial
[ -z "$HEAPSTART" ] && [ -e $src/$p.heapstart ] && HEAPSTART=$(cat $src/$p.heapstart)   # (cli.b's: below 0x20000)
w=$d/build/$p${CG:+.cg}$nomdc${LOAD:+.load}${SDRAM:+.sdram}${SDW:+.w$SDW}${WB:+.wb$WB}${UNCACHED:+.nc}${RATIO:+.r$RATIO}${MHZ:+.${MHZ}m}${VIDEO:+.vid${VIDEO#1}}${TICK_KHZ:+.t$TICK_KHZ}${ICAW:+.ia$ICAW}${DCAW:+.da$DCAW}${ICWAYS:+.iw$ICWAYS}${DCWAYS:+.dw$DCWAYS}${ICHASH:+.ih}${DCHASH:+.dh}${SDIMG:+.$SDIMG}${SDTYPE:+.sdt$SDTYPE}${CODESTART:+.at$CODESTART}${BOOT:+.boot}${SIM:+.$SIM}; mkdir -p $w; cd $w   # LOAD and SDRAM runs apart: all can run at once
if [ -e $src/$p.s ] && [ $src = $sw ]; then cp $src/$p.s $p.tmp.s
elif [ -n "$CG" ]; then                                 # the compiler (../compiler): each module from its
  cg=$(cd $d/../compiler && pwd)                        # .b, then scheduled; linked with its bcpllib
  ( flock 9; make -s -C $cg > $d/build/cgmake.log 2>&1 ) 9> $d/build/cgmake.lock || { cat $d/build/cgmake.log; exit 1; }
  # cintsys limits its command line, so it compiles here with short names: the compiler and each
  # module linked in, with the files they GET from the source's directory (libhdr is BCPLHDRS's)
  ln -sf $cg/build/bcplopc7 bcplopc7
  getlinks() { local f g; for g in $(sed -n 's/^ *GET *"\([^"]*\)".*/\1/p' $1); do
      for f in $g $g.b $g.h; do [ -f $src/$f ] && [ ! -e $f ] && { ln -s $src/$f $f; getlinks $src/$f; }; done; done; }
  asm=
  for m in $p ${mods:+streams devices fat} ${heap:+heap}; do
    ln -sf $src/$m.b $m.b; getlinks $src/$m.b
    cintsys -c bcplopc7 $m.b to $m.cg.s noselst > $m.cg.log 2>&1
    [ $? = 0 ] && ! grep -qi error $m.cg.log || { cat $m.cg.log; rm -f $m.cg.s; exit 1; }
    python3 $cg/opc7sched.py $m.cg.s $m.sched.s || exit 1
    [ $m = heap ] || asm="$asm -a $m.sched.s"
  done
  python3 $opc/bcpl/sial2opc.py --opc7 --codestart ${CODESTART:-0x2000} ${HEAPSTART:+--heapstart $HEAPSTART} $asm -a $cg/build/bcpllib.sched.s ${heap:+-a heap.sched.s} -s $opc/bcpl/opc7_syslib.s -s $muldiv $asmmods -s $d/firmware/opc7sys_plat.s -g $opc/bcpl/ext_sial.h > $p.tmp.s || exit 1
else
  python3 $opc/bcpl/sial2opc.py --opc7 --codestart ${CODESTART:-0x2000} ${HEAPSTART:+--heapstart $HEAPSTART} -f $src/$p.sial $mods -f $lib $heap -s $opc/bcpl/opc7_syslib.s -s $muldiv $asmmods -s $d/firmware/opc7sys_plat.s -g $opc/bcpl/ext_sial.h -o > $p.tmp.s || exit 1
fi
# <prog>.order: its busiest routines first in memory, for the instruction cache (reorder.py, 21/12/2026; ORDER=0: not;
# ORDER=file: that list, a full path)
order=${ORDER:-$src/$p.order}
[ -z "$ORDER" ] || [ "$ORDER" = 0 ] || [ -e "$ORDER" ] || { echo "no list $ORDER"; exit 1; }
if [ "$order" != 0 ] && [ -e "$order" ]; then python3 $d/reorder.py $p.tmp.s $p.tmp.s $order || exit 1; fi
cat $opc/include/opc7/macros.s $p.tmp.s $d/firmware/opc7sys_defs.s $d/firmware/opc7sys_slots.s > $p.s && rm $p.tmp.s
python3 $opc/opc7/opc7asm.py -g sparse $p.s $p.hex > $p.lst || { tail -3 $p.lst; exit 1; }
# an assembler program's "# sysrun-with: prog addr" lines: those BCPL programs, built for those
# addresses (CODESTART), go in the image too (a CLI's test: software/clirun.s)
if [ -e $src/$p.s ] && [ $src = $sw ]; then
  sed -n 's/^ *# *sysrun-with: *//p' $src/$p.s | while read wp wa; do
    ( cd $d && CODESTART=$wa IMAGE=1 LOAD= ./sysrun.sh $wp ) || exit 1
    cat $d/build/$wp${CG:+.cg}$nomdc${SDRAM:+.sdram}${SDW:+.w$SDW}${WB:+.wb$WB}${UNCACHED:+.nc}${RATIO:+.r$RATIO}${MHZ:+.${MHZ}m}${VIDEO:+.vid${VIDEO#1}}${TICK_KHZ:+.t$TICK_KHZ}${SDIMG:+.$SDIMG}.at$wa${SIM:+.$SIM}/$wp.hex >> $p.hex
  done || exit 1
fi
cat $opc/include/opc7/macros.s $d/firmware/opc7sys_defs.s $d/firmware/opc7sys_slots.s $d/firmware/opc7sys_loader.s $d/firmware/opc7sys_boot.s $d/firmware/opc7sys_rom.s $d/firmware/opc7sys_screen.s $d/firmware/opc7sys_colour.s $d/firmware/opc7sys_km.s $d/firmware/opc7sys_sd.s $d/firmware/opc7sys_font.s $d/firmware/opc7sys_keys.s $d/firmware/opc7sys_strings.s $d/firmware/opc7sys_jump.s > loader.s
python3 $opc/opc7/opc7asm.py -g sparse loader.s loader.hex > loader.lst || { tail -3 loader.lst; exit 1; }
python3 $d/mkbin.py $p.hex $p.bin > /dev/null || exit 1  # the program file, for the SD card (BOOT, the CLI)
python3 $d/sysimg.py $p.hex rom.hex ram.hex $aw --rom loader.hex || exit 1
[ -n "$IMAGE" ] && exit 0                  # IMAGE=1: the image only (the Makefile's images, for the board)
if [ -n "$BOOT" ]; then
  printf '@01000\n00000000\n' > ram.hex                  # nothing loaded: the ROM boots it from the card
  : > uart.in
elif [ -n "$LOAD" ]; then
  python3 $d/sysload.py $p.hex --text --ram-aw $aw ${CODESTART:+--go $CODESTART} > uart.in 2> load.sum || exit 1
  printf '@01000\n00000000\n' > ram.hex                  # nothing loaded yet
else
  printf "g${CODESTART:+ ${CODESTART#0x}}\r" > uart.in
fi
if [ -n "$STDIN" ]; then cat "$STDIN" >> uart.in; elif [ -e $src/$p.stdin ]; then cat $src/$p.stdin >> uart.in; fi
rm -f ps2.in; [ -e $src/$p.ps2 ] && cp $src/$p.ps2 ps2.in        # keys for sys_tb.v's PS/2 keyboard
# the SD card's image (sys_tb.v's sdcard_model.v): build/sd16.hex, FAT16 (or SDIMG=fat32: build/sd32.hex),
# made by mksdimg.py the first time; SDTYPE=1 makes the card an SDSC one, SDTYPE=2 an SDSC version 1
# (sdcard_model.v's TYPE)
img=sd16; mb=8; [ "$SDIMG" = fat32 ] && { img=sd32; mb=40; }
( flock 9; [ $d/build/$img.hex -nt $d/mksdimg.py ] || python3 $d/mksdimg.py $d/build/$img.img --fat ${img#sd} > /dev/null ) 9> $d/build/sdimg.lock || exit 1
ln -sf $d/build/$img.hex sd.hex
if [ -n "$BOOT" ]; then                    # BOOT=1: a card of its own, with the program as CLI.BIN
  cp $p.bin card.bin                      # (BOOT=badsum: its checksum spoilt, which the ROM must refuse)
  [ "$BOOT" = badsum ] && { python3 $d/mkbin.py $p.hex card.bin --bad-sum > /dev/null || exit 1; }
  # <prog>.sdfiles: "name prog addr" lines: those programs, built for addr, on the card too as name
  adds=
  if [ -e $src/$p.sdfiles ]; then
    while read fn fp fa; do
      ( cd $d && CODESTART=$fa IMAGE=1 BOOT= LOAD= HEAPSTART= ./sysrun.sh $fp > /dev/null ) || { echo "sdfiles: $fp failed"; exit 1; }
      adds="$adds --add $fn=$d/build/$fp${CG:+.cg}$nomdc${SDRAM:+.sdram}${SDW:+.w$SDW}${WB:+.wb$WB}${UNCACHED:+.nc}${RATIO:+.r$RATIO}${MHZ:+.${MHZ}m}${VIDEO:+.vid${VIDEO#1}}${TICK_KHZ:+.t$TICK_KHZ}${SDIMG:+.$SDIMG}.at$fa/$fp.bin"
    done < <(grep -v '^ *#' $src/$p.sdfiles)
  fi
  python3 $d/mksdimg.py sdboot.img --fat ${img#sd} --cli card.bin $adds > /dev/null || exit 1
  ln -sf sdboot.hex sd.hex
fi
# the testbench's parameters, then the simulator: a binary compiled by Verilator (the default, 28/11/2026:
# about 50 times faster than Icarus), built once for each set of parameters and sources, in
# build/vl/<hash>/ (under a lock, so that sysall.sh's parallel runs share it); or with SIM=icarus,
# Icarus (iverilog, vvp), whose runs have work files of their own (build/<prog>...icarus/). The two
# run a program to the same cycle (sys_tb.v works on the falling edge for that).
par="SD_MB=$mb ${SDTYPE:+SD_TYPE=$SDTYPE} ${SDRAM:+SDRAM=1} ${UNCACHED:+CACHE=0} ${RATIO:+RATIO=$RATIO} ${MHZ:+CLK_KHZ=$(echo "$MHZ * 1000 / 1" | bc)} ${CAP_T:+CAP_T=$CAP_T} ${SDW:+SDW=$SDW} ${CAP_NEG:+CAP_NEG=$CAP_NEG} ${WB:+WB=$WB} ${VIDEO:+VIDEO=$VIDEO} $([ "${MDC:-1}" = 0 ] && echo MDC=0) ${VMODE:+VMODE=$VMODE} ${TICK_KHZ:+TICK_KHZ=$TICK_KHZ} ${ICAW:+IC_AW=$ICAW} ${DCAW:+DC_AW=$DCAW} ${ICWAYS:+IC_WAYS=$ICWAYS} ${DCWAYS:+DC_WAYS=$DCWAYS} ${ICHASH:+IC_HASH=1} ${DCHASH:+DC_HASH=1}"
hdl="$d/hardware/sys_tb.v $d/hardware/opc7hsys.v $d/hardware/opc7_uart.v $d/hardware/sdram_ctrl.v $d/hardware/sdram_model.v $d/hardware/opc7_cache.v $d/hardware/opc7_memsys.v $d/hardware/opc7_video.v $d/hardware/opc7_video_col.v $d/hardware/opc7_int.v $d/hardware/opc7_ps2.v $d/hardware/opc7_spi.v $d/hardware/opc7_mdc.v $d/hardware/sdcard_model.v $d/hardware/mcp7940_model.v $d/../cpu/opc7hpcpu.v"
rm -f sdwrites.hex sdafter.img
if [ $p = basic -o $p = cli ]; then tmo=7000; SIMARGS="$SIMARGS +maxcycles=600000000"; else tmo=3600; fi   # BASIC's suite, the CLI's (BASIC loaded 3 times): over 200M cycles
if [ "$SIM" != icarus ]; then
  vd=$d/build/vl/$( (echo $par $hdl; cat $hdl) | md5sum | cut -c1-12); mkdir -p $d/build/vl
  ( flock 9
    [ -x $vd/Vsys ] || verilator --binary --timing -O3 -Wno-fatal -Wno-lint -Wno-style --top-module sys_tb \
      $(for x in $par; do echo -G$x; done) -Mdir $vd -o Vsys $hdl > $vd.log 2>&1 || { tail $vd.log; exit 1; }
  ) 9> $vd.lock || exit 1
  ln -sf $vd/Vsys Vsys                     # (order/search.py runs it again)
  timeout ${TIMEOUT:-$tmo} $vd/Vsys +verilator+quiet $SIMARGS > sim.log
else
  iverilog -o sim $(for x in $par; do echo -P sys_tb.$x; done) $hdl || exit 1
  timeout ${TIMEOUT:-$tmo} vvp -n sim $SIMARGS > sim.log
fi
tail -1 sim.log
# the program's output: uart.out after the loader's echo of the last g (so the last run, after any
# +resets or +break_at); with LOAD, the loader must have accepted every command (no '?') before the
# first g and given the image's sum
BOOT=$BOOT python3 - $LOAD <<'PY' || exit 1
import os, sys
out = open('uart.out', errors='replace').read()      # a break can cut a character short
if os.environ.get('BOOT'):                           # booted from the card: after the ROM's line
    k = out.find('boot: CLI.BIN\n')
    if k < 0:
        sys.exit('FAIL: not booted (uart.out)')
    open('prog.out', 'w').write(out[k + 14:])
    sys.exit(0)
import re
gs = list(re.finditer(r'> g( [0-9A-Fa-f]+)?\n', out))     # the echoes of g (or g addr)
if not gs:
    sys.exit('FAIL: no g in uart.out')
i = gs[0].start()
open('prog.out', 'w').write(out[gs[-1].end():])
if len(sys.argv) > 1:
    loader = out[:i].split('\n')
    if '?' in loader:
        sys.exit('FAIL: the loader rejected a command (uart.out)')
    if open('load.sum').read().strip() not in loader:
        sys.exit('FAIL: the loader\'s sum is not the image\'s (uart.out, load.sum)')
PY
# the card after the run (04/12/2026): its writes (sdcard_model.v's log) applied to a copy of its image,
# sdafter.img; <prog>.sdcheck, a shell script run here with it as \$1, adds what it says to prog.out
if [ -e sdwrites.hex ]; then python3 $d/sdapply.py $(readlink -f sd.hex | sed 's/\.hex$/.img/') sdwrites.hex sdafter.img 2> /dev/null; fi
if [ -e $src/$p.sdcheck ]; then
  [ -e sdafter.img ] || cp $(readlink -f sd.hex | sed 's/\.hex$/.img/') sdafter.img
  bash $src/$p.sdcheck sdafter.img >> prog.out 2>&1
fi
exp=$d/expected/$p.expected; [ -e $exp ] || exp=$src/$p.expected; [ -e $exp ] || exp=$src/$p.emu.stdout
vary=$d/expected/$p.vary; [ -e $vary ] || vary=
if [ -e $exp ]; then
  if python3 $d/sysexp.py prog.out $exp $vary; then echo "PASS $p: UART output identical to $(basename $exp)${vary:+ (but the timings)}${LOAD:+ (loaded through the loader)}"; else echo "FAIL $p: diff $w/prog.out $exp"; exit 1; fi
fi
