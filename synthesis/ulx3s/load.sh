#!/bin/bash
# load.sh FILE.bit - load a bitstream into the ULX3S's FPGA (its SRAM: gone at power off) and wait for the serial port, which
# the loader takes away for a second or two; tries again if the USB device isn't ready
P=${PORT:-$(ls /dev/serial/by-id/*ULX3S* 2>/dev/null | head -1)}
for i in 1 2 3 4; do
  if out=$(openFPGALoader -b ulx3s "$1" 2>&1); then
    for j in $(seq 20); do sleep 0.5; ls /dev/serial/by-id/*ULX3S* > /dev/null 2>&1 && { sleep 0.5; echo "loaded $1"; exit 0; }; done
  fi
  sleep 2
done
echo "not loaded: $(echo "$out" | tr '\r' '\n' | tail -2)"; exit 1
