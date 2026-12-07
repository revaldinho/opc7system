# Wiring the Tang Nano 20K: VGA and PS/2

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

The right header has more power pins: 5V at position 1, and GND at 2 and 12, with 3V3 at 13.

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

## The SD card

The microSD card needs no wiring: the slot is on the underside of the board, below the USB-C socket. Use a card
formatted FAT16 or FAT32 (exFAT is not supported). See `storage.md` for the files the boot expects (`CLI.BIN`).

Two header pins share signals with the slot: 85 (position 4 on the left header) and 80. They are the card's DAT1
and DAT2 lines, which must stay high in SPI mode, so leave both unconnected.

## Checking

Build and load the bitstream (`synthesis/tangnano20k/build_sys.sh loader`; see that directory's README). At
reset the loader's banner appears on the screen and on the serial port. With a card holding `CLI.BIN`, the CLI
starts instead, and keys typed on the PS/2 keyboard appear at its prompt.
