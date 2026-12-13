# Wiring the Tang Nano 20K: VGA, PS/2 and the MAX II keyboard

The OPC7 system needs only two things wired to the Tang Nano 20K: a VGA monitor, through a Digilent Pmod VGA, and
a PS/2 keyboard. Everything else is on the board. The UART is the USB-C port's serial bridge, at 115200 baud. The
microSD card goes in the slot under the board, and button S1 is reset. The pins are set in
`synthesis/tangnano20k/tn20k_sys.cst` and `tn20k_video.cst`.

## The header pins

All seven signals are on the **left** header, counting from the **USB-C end** (the board's top, as in Sipeed's
pin diagram):

| Position | FPGA pin | Signal | Goes to |
|---|---|---|---|
| 8 | 27 | VGA red | Pmod VGA J1 pins 1-4 (R0-R3), tied together |
| 9 | 28 | VGA green | Pmod VGA J2 pins 1-4 (G0-G3), tied together |
| 10 | 25 | VGA horizontal sync | Pmod VGA J2 pin 7 (HS) |
| 11 | 26 | VGA vertical sync | Pmod VGA J2 pin 8 (VS) |
| 12 | 29 | VGA blue | Pmod VGA J1 pins 7-10 (B0-B3), tied together |
| 13 | 30 | PS/2 clock | socket pin 5 |
| 14 | 31 | PS/2 data | socket pin 1 |
| 19 | 3V3 | 3.3 V | Pmod VGA VCC; the keyboard's supply (below) |
| 20 | GND | ground | Pmod VGA GND; socket pin 3 |

The right header has more power pins: 5V at position 1, GND at 2 and 15, and 3V3 at 16 (from Sipeed's pin diagram;
corrected 13/12/2026). Its signal pins are in the MAX II section below.

All the signal pins are 3.3 V I/O, and none of them is 5 V tolerant. Pins 25-29 are otherwise only used by the
board's LCD connector, so leave that connector empty.

## VGA: the Pmod VGA

The Pmod VGA has two 12-pin connectors, J1 and J2. On each, pins 1-6 are the top row and 7-12 the bottom row.
Pins 5 and 11 are GND, and pins 6 and 12 are VCC. Connect the GND and VCC pins of both connectors to the Tang
Nano's GND and 3V3.

The display is monochrome, so each colour is one pin. Tie that colour's four resistor inputs together, as in the
table. The foreground, background and border colours are then any of the eight R, G, B combinations: by default
white on black, set through display control port 0x40.

The picture is 512 x 256 pixels, shown at 1024 x 768 and 60 Hz. Any monitor that takes that mode will do. If the
picture is missing, check that the VGA plug is pushed fully home.

## PS/2 keyboard

A 6-pin mini-DIN socket, with pins as numbered on the socket (keyboard side):

| Socket pin | Signal | To |
|---|---|---|
| 1 | data | FPGA pin 31 (left header, position 14) |
| 3 | ground | GND |
| 4 | supply | 3V3 (see below) |
| 5 | clock | FPGA pin 30 (left header, position 13) |
| 2, 6 | not connected | |

- **Pull-ups:** the clock and data lines are open collector. The FPGA's internal pull-ups are switched on, and
  that has been enough. Pull-ups of 4.7 kOhm from each line to 3V3 are safer, especially with long leads.
- **Supply:** the keyboard used here works at 3.3 V, so it runs from 3V3 and its lines go straight to the FPGA.
  Many keyboards do, but not all. A keyboard that needs 5 V must be powered from 5V, with a bidirectional level
  shifter on clock and data (for example the common BSS138 MOSFET boards, 3.3 V on one side and 5 V on the
  other). Never connect a 5 V keyboard's lines to the FPGA directly.
- **Layout:** the keyboard is read as scan code set 2, with the UK layout. For a US layout, make the key
  tables with `system/mkkeys.py us` and rebuild the ROM.

## MAX II keyboard (parallel ASCII)

The Maxi Switch MAX II sends each key as 7 data bits and a strobe, at 5 V TTL levels. The FPGA's pins are not 5 V
tolerant, so the 8 signals go through one **74LVC245** octal buffer powered at **3.3 V**: its inputs accept 5 V,
and its outputs are 3.3 V. The data and strobe pins are on the **right** header (USB-C end at the top), chosen to avoid the
board's own uses of that header (below). The receiver in the FPGA isn't built yet: these pins are reserved
for it (planned 13/12/2026).

The keyboard's card edge, solder side up (the pads are on that side) with the edge towards you:

![The MAX II card edge, solder side up and edge towards you: 18 pads V to A from left to right, then the notch. A-E function keys, F strobe, H J K L M N P data bits 6, 7, 5, 4, 3, 2, 1, R +5 V, S ground, T U V not connected](img/maxii-edge.svg)

| MAX II edge pin | Signal | 74LVC245 input | 74LVC245 output | FPGA pin | Right header position |
|---|---|---|---|---|---|
| P | data bit 1 (least significant) | A1 (pin 2) | B1 (pin 18) | 76 | 3 |
| N | data bit 2 | A2 (pin 3) | B2 (pin 17) | 42 | 5 |
| M | data bit 3 | A3 (pin 4) | B3 (pin 16) | 41 | 6 |
| L | data bit 4 | A4 (pin 5) | B4 (pin 15) | 48 | 10 |
| K | data bit 5 | A5 (pin 6) | B5 (pin 14) | 49 | 12 |
| F | strobe | A6 (pin 7) | B6 (pin 13) | 86 | 13 |
| H | data bit 6 | A7 (pin 8) | B7 (pin 12) | 72 | 17 |
| J | data bit 7 | A8 (pin 9) | B8 (pin 11) | 71 | 18 |

The rest of the wiring:

| Connection | To |
|---|---|
| 74LVC245 pin 20 (VCC) | 3V3 (right header position 16) |
| 74LVC245 pin 10 (GND) | GND (right header position 15) |
| 74LVC245 pin 1 (DIR) | 3V3: A to B, keyboard to FPGA |
| 74LVC245 pin 19 (/OE) | GND: always enabled |
| MAX II edge pin R (+5 V) | 5V (right header position 1); the keyboard takes about 90 mA |
| MAX II edge pin S (ground) | GND (right header position 2) |
| MAX II edge pins T (+12 V), U (-12 V), V (serial) | not connected: they are for the serial option |

The function keys go through a **second 74LVC245**, wired the same way (VCC to 3V3, GND to GND, DIR to 3V3, /OE
to GND). Measured on the keyboard (13/12/2026): A and B are the two ends of function 2's switch, and C and D of
function 1's, bare contacts not connected to +5 V or ground. E is function 3's output, pulled up to +5 V on the
keyboard through 5.1 kOhm and pulled to ground while the key is held. With one end of each bare switch grounded
and a pull-up on the other, the FPGA reads 0 while a function key is held:

| MAX II edge pin | Signal | 74LVC245 input | 74LVC245 output | FPGA pin | Header position |
|---|---|---|---|---|---|
| C | function 1: the blank key above the gap between LF and ENTER | A1 (pin 2) | B1 (pin 18) | 53 | right 19 |
| A | function 2: the blank key below the wide ENTER key | A2 (pin 3) | B2 (pin 17) | 52 | right 20 |
| E | function 3: the REPT key | A3 (pin 4) | B3 (pin 16) | 73 | left 1 |
| D, B | function 1 and 2's other ends | not used | | GND | |

- **Pull-ups:** 10 kOhm from each of C and A to the keyboard's +5 V (edge pin R). E needs none: it has its own.
- **Unused inputs:** tie the second 245's spare inputs A4-A8 (pins 5-9) to GND.
- Pins 53 and 52 are the HDMI connector's EDID lines, harmless with nothing plugged into it. Pin 73 is at the
  USB-C end of the left header; the right header has no other free pins (below).

- **The keyboard's edge pins** are lettered as in its leaflet (no G, I, O or Q): 18 pads at 0.156" pitch, A at
  the notch end. R and S are confirmed as +5 V and ground by their tracks to the supply capacitor; the rest are
  from the leaflet.
- **The strobe:** about 20 us per key. Its polarity is set by an option diode that isn't fitted on this
  keyboard, so it is still to be measured; the receiver can be made to take either.
- **The pins avoided** on the right header: 80 is the SD card's DAT2, which must stay high, so leave it
  unconnected. 56, 54, 55 and 51 go to the audio amplifier, and 79 to the WS2812 LED. 42, 41, 48 and 49 are shared only with the LCD connector, which stays empty, as for
  the VGA pins.
- **Spare pins** if needed later: 74, 75 and 77 on the left header (positions 2, 3 and 5; 77 is otherwise only
  the LCD connector's clock).
- Check the positions against the board before powering up: they are from Sipeed's pin diagram, which agrees
  with the left-header positions already in use.

## The SD card

The microSD card needs no wiring: the slot is on the underside of the board, below the USB-C socket. Use a card
formatted FAT16 or FAT32 (exFAT is not supported). See `storage.md` for the files the boot expects (`CLI.BIN`).

Two header pins share signals with the slot: 85 (position 4 on the left header) and 80. They are the card's DAT1
and DAT2 lines, which must stay high in SPI mode, so leave both unconnected.

## Checking

Build and load the bitstream (`synthesis/tangnano20k/build_sys.sh loader`; see that directory's README). At
reset the loader's banner appears on the screen and on the serial port. With a card holding `CLI.BIN`, the CLI
starts instead, and keys typed on the PS/2 keyboard appear at its prompt.
