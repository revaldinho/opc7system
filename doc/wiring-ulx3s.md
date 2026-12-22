# Wiring the ULX3S: VGA and PS/2

The ULX3S (v3.0.8) needs two things wired to it for the colour display: a VGA monitor, through a Digilent Pmod VGA,
and a PS/2 keyboard. All sixteen signals are on header **J1**. The UART is the US1 USB port's serial bridge, at
115200 baud. The microSD card goes in the board's slot, and button PWR (BTN0) is reset. The pins are set in
`synthesis/ulx3s/ulx3s_sys.lpf`. The display was tried on the board on 22/12/2026, wired as below: the picture, every
colour bit in order (ramps of grey, red, green and blue in 16 steps), and both signals, 1024 x 768 and 720 x 400;
then the keyboard, the CLI typed at from it.

## The header pins

![Header J1 as seen on the board: the silkscreen's pwr marks and pair numbers 0-6 and 7-13; the inner row (even pins, GN) with HS, VS, PS/2 data and blue; the row along the board's edge (odd pins, GP) with green, PS/2 clock and red](img/ulx3s-j1.svg)

A printable bench sheet with this and the tables below, a box to tick for each lead: [wiring-ulx3s.html](wiring-ulx3s.html)
(open it in a browser and print; one A4 page). `gen_wiring_ulx3s.py` draws the picture.

J1 is two rows of 20 pins, with male headers taking female Dupont leads. The silkscreen marks only the power pins
(pwr: pins 1-4, 19-22 and 37-40) and the columns between them, 0-6 and 7-13: the GP/GN pair numbers, column 0 being
pins 5 and 6. **The odd pins, GP, are the row along the board's edge**, and the even pins, GN, the inner row, as in emard's
`ulx3s_v20.lpf`. Found on the board (22/12/2026): wired with the rows the other way round there was no picture; a
build with each GP/GN pair swapped gave a correct one, and the leads were then moved to the rows here and the
display checked again in both signals.

| J1 pin | Board label | FPGA ball | Signal | Goes to |
|---|---|---|---|---|
| 5 | GP0 | B11 | VGA green bit 0 | Pmod VGA J2 pin 1 (G0) |
| 6 | GN0 | C11 | VGA horizontal sync | Pmod VGA J2 pin 7 (HS) |
| 7 | GP1 | A10 | VGA green bit 1 | Pmod VGA J2 pin 2 (G1) |
| 8 | GN1 | A11 | VGA vertical sync | Pmod VGA J2 pin 8 (VS) |
| 9 | GP2 | A9 | VGA green bit 2 | Pmod VGA J2 pin 3 (G2) |
| 11 | GP3 | B9 | VGA green bit 3 (most significant) | Pmod VGA J2 pin 4 (G3) |
| 13 | GP4 | A7 | PS/2 clock | Pmod PS/2 pin 3 (C1); or a mini-DIN socket's pin 5 |
| 14 | GN4 | A8 | PS/2 data | Pmod PS/2 pin 1 (D1); or a mini-DIN socket's pin 1 |
| 23 | GP7 | A6 | VGA red bit 0 | Pmod VGA J1 pin 1 (R0) |
| 24 | GN7 | B6 | VGA blue bit 0 | Pmod VGA J1 pin 7 (B0) |
| 25 | GP8 | A4 | VGA red bit 1 | Pmod VGA J1 pin 2 (R1) |
| 26 | GN8 | A5 | VGA blue bit 1 | Pmod VGA J1 pin 8 (B1) |
| 27 | GP9 | A2 | VGA red bit 2 | Pmod VGA J1 pin 3 (R2) |
| 28 | GN9 | B1 | VGA blue bit 2 | Pmod VGA J1 pin 9 (B2) |
| 29 | GP10 | C4 | VGA red bit 3 (most significant) | Pmod VGA J1 pin 4 (R3) |
| 30 | GN10 | B4 | VGA blue bit 3 (most significant) | Pmod VGA J1 pin 10 (B3) |
| 3.3 V | as marked (J2's are marked clearly: used here) | | supply | Pmod VGA J1 and J2 pins 6 and 12; Pmod PS/2 pin 6 (VDD) |
| GND | as marked (J2's) | | ground | Pmod VGA J1 and J2 pins 5 and 11; Pmod PS/2 pin 5 |

J1 pins 10, 12 and 15-18 (GN2, GN3, GP5, GN5, GP6, GN6) are left free. The power pins are at the ends of the header
and in the gap between pins 18 and 23. Take 3.3 V and GND from pins the board's silkscreen marks so. Never use a
5 V pin: none of the FPGA's pins is 5 V tolerant.

Avoided: J1's GP11-GP13 and GN11-GN13 (pins 31-36) are shared with the ESP32, and J2's GP14-GP17 with the ADC's inputs.

## VGA: the Pmod VGA

The Pmod VGA has two 12-pin connectors, J1 and J2 (the Pmod's own, not the ULX3S's). On each, pins 1-6 are the top
row and 7-12 the bottom row; pins 5 and 11 are GND and 6 and 12 VCC. Each colour has four inputs to a resistor
ladder, bit 3 the most significant. This assumes Digilent's pinout and ladder order. If the colours come out
banded or the wrong brightness, the order of a colour's four bits is reversed: that is changed in the pin file,
not the wiring.

The display is 12 bits a pixel, 4096 colours. Modes 0-4 are shown at 1024 x 768 and 60 Hz, and modes 5-7 at
720 x 400 and 70 Hz (`colour.md`).

## PS/2 keyboard

Through a Digilent Pmod PS/2 (22/12/2026), a 6-pin Pmod with the keyboard's mini-DIN socket on it:

| Pmod PS/2 pin | Signal | To |
|---|---|---|
| 1 | D1, data | J1 pin 14 (GN4) |
| 2 | D2 | not connected |
| 3 | C1, clock | J1 pin 13 (GP4) |
| 4 | C2 | not connected |
| 5 | GND | GND |
| 6 | VDD | 3.3 V |

The lines are open collector. The FPGA's pull-ups are on, and here clock and data have pull-ups of their own to 3.3 V
as well (4.7 kOhm is usual), safer with long leads. A keyboard that works at 3.3 V can be powered from 3.3 V and wired straight
in. One that needs 5 V needs a bidirectional level shifter on clock and data. Without the Pmod, a 6-pin mini-DIN
socket is wired as on the Tang Nano (`wiring.md`): pin 1 data, 3 ground, 4 supply, 5 clock.
