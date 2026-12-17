#!/bin/bash
# build.sh - the SDRAM bring-up test's bitstream for the ULX3S: build/<MHZ>m.c<CAP_T>[.neg][.burst]/test.bit here.
# MHZ 50 (or 75, 100), CAP_T (default 3), CAP_NEG=1 (the capture half a cycle earlier, sdram_ctrl.v), BURST=1.
# Load it with openFPGALoader -b ulx3s; its report is on the USB serial port at 115200 baud.
set -e; mhz=${MHZ:-50}
case $mhz in 50) pll="1 2 12" ;; 60) pll="5 12 10" ;; 75) pll="1 3 8" ;; 100) pll="1 4 6" ;; *) echo "no PLL setting for $mhz"; exit 2 ;; esac
read ci fb op <<< "$pll"
d=$(cd "$(dirname "$0")" && pwd); r=$(cd $d/../../.. && pwd); w=$d/build/${mhz}m.c${CAP_T:-3}${CAP_NEG:+.neg}${BURST:+.burst}
mkdir -p $w; cd $w
{ echo 'LOCATE COMP "clk25" SITE "G2"; IOBUF PORT "clk25" IO_TYPE=LVCMOS33; FREQUENCY PORT "clk25" 25 MHZ;
LOCATE COMP "btn0_n" SITE "D6"; IOBUF PORT "btn0_n" IO_TYPE=LVCMOS33 PULLMODE=UP;'; grep -E '"(led|uart_tx|wifi_en)' $d/../ulx3s_sys.lpf; cat $d/../ulx3s_sdram.lpf; } > test.lpf
yosys -q -l synth.log -p "read_verilog -DECP5 $d/ulx3s_sdram_test.v $d/../ulx3s_pll.v $d/../../tangnano20k/sdram_test/sdram_test_core.v $r/system/hardware/sdram_ctrl.v; chparam -set CLK_KHZ ${mhz}000 -set CAP_T ${CAP_T:-3} -set CAP_NEG ${CAP_NEG:-0} -set BURST ${BURST:-0} -set PLL_CLKI $ci -set PLL_FB $fb -set PLL_OP $op ulx3s_sdram_test; synth_ecp5 -top ulx3s_sdram_test -json t.json" > /dev/null || { tail synth.log; exit 1; }
nextpnr-ecp5 --json t.json --85k --package CABGA381 --speed 6 --lpf test.lpf --freq $mhz --timing-allow-fail --textcfg t.cfg > pnr.log 2>&1 || { tail pnr.log; exit 1; }
echo "$(basename $w): $(grep 'Max freq' pnr.log | tail -1 | sed 's/Info: //')"
ecppack --compress t.cfg test.bit
