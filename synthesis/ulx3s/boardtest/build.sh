#!/bin/sh
# Build the ULX3S board test into ../build/boardtest/boardtest.bit; load it (SRAM only, gone at power-off) with
#   openFPGALoader -b ulx3s ../build/boardtest/boardtest.bit
set -e
cd "$(dirname "$0")"; B=../../build/boardtest; mkdir -p $B
yosys -q -p "read_verilog boardtest.v ../../../system/hardware/opc7_uart.v; synth_ecp5 -top top -json $B/t.json"
nextpnr-ecp5 --json $B/t.json --85k --package CABGA381 --speed 6 --lpf boardtest.lpf --textcfg $B/t.cfg > $B/pnr.log 2>&1 || { tail $B/pnr.log; exit 1; }
grep "Max freq" $B/pnr.log | tail -1
ecppack --compress $B/t.cfg $B/boardtest.bit
