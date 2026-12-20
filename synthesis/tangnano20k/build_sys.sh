#!/bin/bash
# build_sys.sh loader [synth options] - Tang Nano 20K bitstream of the OPC7 system with the boot loader
# in its ROM and its RAM in the SDRAM (1M words): the bitstream to keep on the board, programs being
# sent by ../../system/sysload.py --ram-aw 20.
# BRAM=1 build_sys.sh loader|prog - the system as before 22/11/2026, its RAM 16K words of block RAM:
# empty, or with prog in it (built by ../../system/sysrun.sh first, which also checks it in
# simulation; the image is checked against the 16K words); at reset the loader's g runs it. Work files: build/<prog>/ here. Prints the resources and
# Fmax, and the bitstream's name. Load it with: openFPGALoader -b tangnano20k build/<prog>/tn20k_sys.fs
# (into SRAM, lost at power off; -f writes the flash instead)
# MHZ (default 81 since 25/11/2026, with the 4K word instruction cache; 54, 72, 94.5, 99, 108) sets the system
# clock and RATIO (default 2, or 1) the SDRAM's, MHZ / RATIO (default 40.5 MHz): build/<prog>/ for the defaults, else
# build/<prog>.<MHZ>m.r<RATIO>/. CAP_T overrides the read capture (sdram_cap below).
# The display (opc7_video.v; VMODE=0 for 800 x 600, VMODE=3 for 720 x 400, a trial) and its pins (tn20k_video.cst) are in by default
# (since 01/12/2026: VIDEO=1 had to be given, and a build without it was easy to load by mistake);
# VIDEO=0 leaves them out, in a build directory with .novid (VMODE=0: .vid0, 3: .vid3).
# sdram_cap MHZ RATIO: the read capture in system cycles (CAP_T), as measured on the board for the
# SDRAM clock MHZ / RATIO: 3 SDRAM cycles at 54 MHz (single reads only: bursts need 2.5, which ratio 1
# can't capture), 2.5 at 40.5 and at 36 (bursts, 23/11/2026); others unmeasured
sdram_cap() {
  case $1/$2 in
    54/1) echo 3 ;; 108/2) echo 6 ;; 81/2) echo 5 ;; 72/2) echo 5 ;;
    *) echo "no measured SDRAM read capture for $1 MHz / $2: set CAP_T" >&2 ;;
  esac
}
# pll_params MHZ: the PLL's dividers (tn20k_pll.v) and the clock in kHz
pll_params() {
  case $1 in
    54)   echo "0 1 16 54000" ;;
    72)   echo "2 7 8 72000" ;;
    81)   echo "0 2 8 81000" ;;
    94.5) echo "1 6 8 94500" ;;
    99)   echo "2 10 8 99000" ;;
    108)  echo "0 3 8 108000" ;;
    *)    echo "no PLL setting for $1 MHz (54, 81, 94.5, 99, 108)" >&2; exit 2 ;;
  esac
}
p=$1; shift; opts="${*:--nowidelut}"
d=$(cd "$(dirname "$0")" && pwd); sys=$(cd $d/../../system && pwd); cpu=$(cd $d/../../cpu && pwd); w=$d/build/$p${BRAM:+.bram}
opc=$(cd $d/../../opc && pwd)
mhz=${MHZ:-81}; ratio=${RATIO:-2}; read idiv fbdiv odiv khz <<< "$(pll_params $mhz)"; [ -n "$khz" ] || exit 2
[ $mhz = 81 ] && [ $ratio = 2 ] || w=$w.${mhz}m.r$ratio
VIDEO=${VIDEO-1}; [ "$VIDEO" = 0 ] && VIDEO=          # the display unless VIDEO=0 (below, VIDEO set means in)
[ -z "$VIDEO" ] && w=$w.novid; [ -n "$VMODE" ] && [ "$VMODE" != 1 ] && [ -n "$VIDEO" ] && w=$w.vid$VMODE   # (VMODE=3: 720 x 400, a trial)
w=$w${TAG:+.$TAG}      # TAG: a build directory of its own; SYSPARAMS: opc7hsys parameters, as -set NAME VALUE ...
# REGION: both (the default), 1 or 0: place with region.py's box for the CPU and caches, without, or both (below)
cap=${CAP_T:-$(sdram_cap $mhz $ratio)}; [ -n "$BRAM" ] || [ -n "$cap" ] || exit 2; cap=${cap:-3}
[ $p = loader ] || [ -n "$BRAM" ] || { echo "the SDRAM can't be loaded from a bitstream: build the loader, or use BRAM=1"; exit 2; }
[ $p = loader ] || [ -e $sys/build/$p/$p.hex ] || { echo "run ../../system/sysrun.sh $p first"; exit 2; }
abc=${ABC_SCRIPT-$d/../abc9_delay.scr}; [ -n "$abc" ] && abc=$(readlink -f "$abc")   # (relative to where the script was run)
mkdir -p $w; cd $w
cat $opc/include/opc7/macros.s $sys/firmware/opc7sys_defs.s $sys/firmware/opc7sys_slots.s $sys/firmware/opc7sys_loader.s $sys/firmware/opc7sys_boot.s $sys/firmware/opc7sys_rom.s $sys/firmware/opc7sys_screen.s $sys/firmware/opc7sys_km.s $sys/firmware/opc7sys_sd.s $sys/firmware/opc7sys_font.s $sys/firmware/opc7sys_keys.s $sys/firmware/opc7sys_strings.s $sys/firmware/opc7sys_jump.s > loader.s
python3 $opc/opc7/opc7asm.py -g sparse loader.s loader.hex > loader.lst || { tail -3 loader.lst; exit 1; }
if [ $p = loader ]; then
  python3 $sys/sysimg.py loader.hex rom.hex ram.hex 14 || exit 1        # the loader alone: RAM empty
  printf '@01000\n00000000\n' > ram.hex
else
  python3 $sys/sysimg.py $sys/build/$p/$p.hex rom.hex ram.hex 14 --rom loader.hex || exit 1
fi
# ABC_SCRIPT: the ABC9 script for the LUT mapping (synth_gowin's map_luts with abc9 -script), by default
# ../abc9_delay.scr (20/12/2026): every path mapped for delay, without area recovery (Tang Nano: 28 -> 31 of 32 runs
# meeting 81 MHz, +8% LUTs; ULX3S: median 64.9 -> 66.4 MHz, +29%). ABC_SCRIPT= (empty) keeps synth_gowin's own mapping.
synth="synth_gowin -family gw2a $opts -top tn20k_sys -json sys.json"
[ -n "$abc" ] && synth="synth_gowin -family gw2a $opts -top tn20k_sys -run :map_luts; sort; read_verilog -icells -lib -specify -DTIMING=1 +/abc9_model.v; abc9 -maxlut 4 -script $abc; clean; synth_gowin -family gw2a $opts -top tn20k_sys -run map_cells: -json sys.json"
yosys -q -l synth.log -p "read_verilog -DGOWIN ${BRAM:+-DBRAM_ONLY} ${VIDEO:+-DVIDEO_PINS} $d/tn20k_sys.v $d/tn20k_pll.v $sys/hardware/opc7hsys.v $sys/hardware/opc7_uart.v $sys/hardware/sdram_ctrl.v $sys/hardware/opc7_cache.v $sys/hardware/opc7_memsys.v $sys/hardware/opc7_video.v $sys/hardware/opc7_int.v $sys/hardware/opc7_ps2.v $sys/hardware/opc7_spi.v $sys/hardware/opc7_mdc.v $cpu/opc7hpcpu.v; chparam -set CLK_KHZ $khz -set RATIO $ratio -set CAP_T $cap -set PLL_IDIV $idiv -set PLL_FBDIV $fbdiv -set PLL_ODIV $odiv ${VIDEO:+-set VIDEO 1 -set VMODE ${VMODE:-1}} tn20k_sys; ${SYSPARAMS:+chparam $SYSPARAMS opc7hsys;} $synth" > /dev/null || { tail synth.log; exit 1; }
# nextpnr must have commit 538fd34c (19/11/2026): before it the caches' addresses were not timed.
cst=$d/tn20k_sys.cst; [ -z "$VIDEO" ] || { cat $d/tn20k_sys.cst $d/tn20k_video.cst > sys.cst; cst=$PWD/sys.cst; }
# with the display in VMODE 1 there are two clocks, unrelated, so nextpnr checks each alone, both at MHZ
# (the display's needs 64.8). fmax LOG: the lowest of the final frequencies, with PASS if all pass
nclk=1; [ -n "$VIDEO" ] && [ "$VMODE" != 0 ] && nclk=2
fmax() {
  grep 'Max frequency' $1 | tail -$nclk | awk -v n=$nclk '{for (i = 1; i < NF; i++) if ($(i + 1) == "MHz") f = $i + 0; if (NR == 1 || f < m) m = f; if (!/\(PASS/) bad = 1; c++} END {if (c == n) printf "%.2f %s\n", m, bad ? "FAIL" : "PASS"}'
}
# place and route with SEEDS seeds at once (default 16), keeping the fastest that meets MHZ: the
# cached system's paths are near the clock, and nextpnr's result varies with the seed. REGION (19/12/2026):
# both (the default) runs each seed twice, without and with region.py's box for the CPU and caches (pnr_s<seed>
# and pnr_r<seed>), 2 x SEEDS runs at once; 1 only with the box; 0 only without (the default with BRAM=1).
region=${REGION:-both}; [ -n "$BRAM" ] && [ -z "$REGION" ] && region=0
runs=; [ "$region" = 1 ] || runs="$(seq -f s%g 1 ${SEEDS:-16})"; [ "$region" = 0 ] || runs="$runs $(seq -f r%g 1 ${SEEDS:-16})"
best=; bestf=0; rm -f pnr_[sr]*.json pnr_[sr]*.log     # a seed that fails to route writes no json, and is ignored
for s in $runs; do
  nextpnr-himbaechel --json sys.json --device GW2AR-LV18QN88C8/I7 --vopt family=GW2A-18C --vopt cst=$cst \
    --freq $mhz --seed ${s#?} --timing-allow-fail $( [ ${s%%[0-9]*} = r ] && echo --pre-place $d/region.py) --write pnr_$s.json > pnr_$s.log 2>&1 &
done; wait
for s in $runs; do
  read f r <<< "$(fmax pnr_$s.log)"; [ "$r" = PASS ] && [ -e pnr_$s.json ] || f=
  [ -n "$f" ] && awk "BEGIN{exit !($f > $bestf)}" && { best=$s; bestf=$f; }
done
if [ -z "$best" ] && [ -n "$ALLOW_FAIL" ]; then     # ALLOW_FAIL: the fastest seed even so (for experiments)
  for s in $runs; do
    read f r <<< "$(fmax pnr_$s.log)"; [ -e pnr_$s.json ] || f=
    [ -n "$f" ] && awk "BEGIN{exit !($f > $bestf)}" && { best=$s; bestf=$f; }
  done
  echo "ALLOW_FAIL: seed $best, $bestf MHz, below $mhz MHz"
fi
spread() { for s in $(seq 1 ${SEEDS:-16}); do [ -e pnr_$1$s.log ] && fmax pnr_$1$s.log | cut -d' ' -f1; done | sort -n | tr '\n' ' '; }
[ -n "$best" ] || { echo "no run meets $mhz MHz: without the box $(spread s); with it $(spread r)"; exit 1; }
cp pnr_$best.json pnr.json; cp pnr_$best.log pnr.log
echo "best: seed ${best#?} ($( [ ${best%%[0-9]*} = r ] && echo with || echo without) the box), $bestf MHz"
[ "$region" = 1 ] || echo "  without the box: $(spread s)"; [ "$region" = 0 ] || echo "  with the box: $(spread r)"
grep -E 'Info:\s+(LUT4|ALU|DFF|RAM16SDP4|BSRAM|rPLL|PLL)\b' pnr.log | sed 's/Info://'
grep 'Max frequency' pnr.log | tail -2
/home/parallels/Documents/claude/sial/apycula-venv/bin/gowin_pack -d GW2A-18C -o tn20k_sys.fs pnr.json || exit 1
echo "bitstream: $w/tn20k_sys.fs"
