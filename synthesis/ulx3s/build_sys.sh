#!/bin/bash
# build_sys.sh loader - the OPC7 system on the ULX3S (ulx3s_sys.v) with the boot loader in its ROM and its main memory
# in the SDRAM (1M words, behind the caches), programs being sent by ../../system/sysload.py (--port).
# BRAM=1 build_sys.sh loader|prog - its RAM 64K words of block RAM instead: empty, or with prog in it too (its
# image made by ../../system/sysrun.sh first); sysload.py --ram-aw 16. Work files: build/<prog>/ here.
# Load it with: ./load.sh build/<prog>/ulx3s_sys.bit (into SRAM, lost at power off).
# MHZ (default 60 since 17/12/2026; 40, 50, 62.5, 65, 75) sets the clock, SEEDS (default 16: at 60 MHz some seeds fail) the place and route runs, the
# fastest being kept. SD=1 connects the SD card: the ROM then boots its CLI.BIN, too big for BRAM=1.
# TOPPARAMS: ulx3s_sys parameters as -set NAME VALUE (IC_TAGL, DC_TAGL: the caches' tags in distributed RAM, 1, or block RAM, 0).
# SYSPARAMS: opc7hsys parameters, as -set NAME VALUE ...; TAG: a build directory of its own.
# REGION=0 places without region.py's constraints (the CPU, caches and memory system in a box beside the caches'
# block RAMs; on by default for the SDRAM builds since 19/12/2026, off with BRAM=1).
p=$1; shift; mhz=${MHZ:-60}; aw=16
case $mhz in             # CLKI_DIV, CLKFB_DIV, CLKOP_DIV (the VCO at 400-800 MHz) and the clock in kHz
  40) pll="5 8 15 40000" ;; 50) pll="1 2 12 50000" ;; 60) pll="5 12 10 60000" ;; 62.5) pll="2 5 10 62500" ;;
  65) pll="5 13 9 65000" ;; 75) pll="1 3 8 75000" ;; *) echo "no PLL setting for $mhz MHz"; exit 2 ;;
esac
read ci fb op khz <<< "$pll"
d=$(cd "$(dirname "$0")" && pwd); r=$(cd $d/../.. && pwd); sys=$r/system; opc=$r/opc; f=$sys/firmware
w=$d/build/$p${BRAM:+.bram}; [ $mhz = 60 ] || w=$w.${mhz}m; w=$w${SD:+.sd}${TAG:+.$TAG}
[ $p = loader ] || [ -n "$BRAM" ] || { echo "the SDRAM can't be loaded from a bitstream: build the loader, or use BRAM=1"; exit 2; }
[ $p = loader ] || [ -e $sys/build/$p/$p.hex ] || { echo "run ../../system/sysrun.sh $p first"; exit 2; }
abc=${ABC_SCRIPT-$d/../abc9_delay_ecp5.scr}; [ -n "$abc" ] && abc=$(readlink -f "$abc")   # (relative to where the script was run)
mkdir -p $w; cd $w
cat $opc/include/opc7/macros.s $f/opc7sys_{defs,slots,loader,boot,rom,screen,colour,km,sd,font,keys,strings,jump}.s > loader.s
python3 $opc/opc7/opc7asm.py -g sparse loader.s loader.hex > loader.lst || { tail -3 loader.lst; exit 1; }
if [ $p = loader ]; then
  python3 $sys/sysimg.py loader.hex rom.hex ram.hex $aw || exit 1
  printf '@02000\n00000000\n' > ram.hex
else
  python3 $sys/sysimg.py $sys/build/$p/$p.hex rom.hex ram.hex $aw --rom loader.hex || exit 1
fi
h=$sys/hardware
# ABC_SCRIPT: the ABC9 script for the LUT mapping (synth_ecp5's map_luts with abc9 -script), by default
# ../abc9_delay_ecp5.scr (20/12/2026): every path mapped for delay, without area recovery (Tang Nano: 28 -> 31 of 32 runs
# meeting 81 MHz, +8% LUTs; ULX3S: median 64.9 -> 66.4 MHz, +29%). ABC_SCRIPT= (empty) keeps synth_ecp5's own mapping.
synth="synth_ecp5 -top ulx3s_sys -json sys.json"
[ -n "$abc" ] && synth="synth_ecp5 -top ulx3s_sys -run :map_luts; techmap -map +/lattice/latches_map.v; abc9 -script $abc; clean; synth_ecp5 -top ulx3s_sys -run map_cells: -json sys.json"
yosys -q -l synth.log -p "read_verilog -DECP5 ${BRAM:+-DBRAM_ONLY} ${SD:+-DSD_CARD} $d/ulx3s_sys.v $d/ulx3s_pll.v $h/opc7hsys.v $h/opc7_uart.v $h/sdram_ctrl.v $h/opc7_cache.v $h/opc7_memsys.v $h/opc7_video.v $h/opc7_video_col.v $h/opc7_int.v $h/opc7_ps2.v $h/opc7_spi.v $h/opc7_mdc.v $r/cpu/opc7hpcpu.v; chparam -set CLK_KHZ $khz -set RAM_AW $aw -set PLL_CLKI $ci -set PLL_FB $fb -set PLL_OP $op ${TOPPARAMS} ulx3s_sys; ${SYSPARAMS:+chparam $SYSPARAMS opc7hsys;} $synth" > /dev/null || { tail synth.log; exit 1; }
rm -f pnr_s*; cat $d/ulx3s_sys.lpf $d/ulx3s_sdram.lpf > sys.lpf
pre=; [ "${REGION:-${BRAM:+0}}" = 0 ] || pre=$d/region.py
for s in $(seq 1 ${SEEDS:-16}); do
  nextpnr-ecp5 --json sys.json --85k --package CABGA381 --speed 6 --lpf sys.lpf --freq $mhz --seed $s \
    --timing-allow-fail ${pre:+--pre-place $pre} --textcfg pnr_s$s.cfg > pnr_s$s.log 2>&1 &
done; wait
fm() { grep 'Max frequency' $1 | grep -v pclk | tail -1 | grep -o '[0-9.]* MHz' | head -1 | sed 's/ MHz//'; }
best=$(for s in $(seq 1 ${SEEDS:-16}); do [ -s pnr_s$s.cfg ] && echo "$(fm pnr_s$s.log) $s"; done | sort -rn | head -1)
read bf s <<< "$best"; [ -n "$s" ] || { echo "no seed routed"; tail -3 pnr_s1.log; exit 1; }
echo "seed $s of ${SEEDS:-16}: $(for l in pnr_s*.log; do fm $l; done | sort -n | tr '\n' ' ')"
cp pnr_s$s.log pnr.log; grep -E '(TRELLIS_COMB|TRELLIS_FF|TRELLIS_RAMW|DP16KD|EHXPLLL):' pnr.log | sed 's/Info://'
awk "BEGIN{exit !($bf >= $mhz)}" || { echo "below $mhz MHz: no bitstream"; exit 1; }
ecppack --compress pnr_s$s.cfg ulx3s_sys.bit && echo "bitstream: $w/ulx3s_sys.bit"
