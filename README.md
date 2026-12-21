# opc7system: a Harvard, pipelined OPC7 and an FPGA computer around it

OPC7HP is an alternative implementation of the 32 bit OPC7 from the
[OPC series](https://github.com/revaldinho/opc): the same instruction set, with separate
instruction and data ports (Harvard) and a four stage pipeline. Around it is an FPGA system
with a boot ROM, main memory in SDRAM, a UART boot loader and GPIO, running on the Tang Nano 20K.
The FPGA system provides VGA output, a PS/2 keyboard input and FAT file handling to use
the Nano 20K's built it micro SD card slot for mass storage.

Originally the OPC7 was programmed in assembler and in BCPL, using the SIAL2OPC tool. This
repository provides additional programming tools. Firstly there is an alternative BCPL route,
which generates OPC7 code directly by adding an OPC7 code generator backend to the BCPL toolset.
Code generated in this way can be up to twice as efficient as code generated through the original SIAL
translation route. Secondly, a new OPC7 BASIC is provided. This is a BBC BASIC-like language,
able to run many programs written for the BBC Micro and Master computers as well as Z80 systems
such as the AgonLight. The BASIC interpreter itself is written in BCPL.

Full system documentation and language and firmware reference guides are provided in the `docs/`
folder.

![opc7system on a Tang Nano 20K board running the file manager on start-up](docs/img/opc7system_tang20k.jpg)

Also

This work started in the OPC repository as `opc7hp/` and moved here on 23/11/2026, with its history.
It depends on the OPC repository, included as the git submodule `opc/`, for the original OPC7
(`opc/opc7`: opc7cpu.v, the emulators, the assembler, the claude-tests and bcpltests), the OPC7
include files (`opc/include/opc7`) and the BCPL tools (`opc/bcpl`). Clone with

    git clone --recursive <this repository>

or, in a clone made without it, `git submodule update --init`. The submodule is pinned to a
particular OPC commit; to move to a later one, `git -C opc pull origin master`, check, and commit
the new `opc` pointer here. A change to the OPC7 tools is made and pushed in the OPC repository
first, then picked up here the same way.

The test programs the system runs (opc/opc7/claude-tests and opc/opc7/bcpltests) are compiled from
BCPL, so they need building once in a new clone, with cintsys (the BCPL Cintcode system) on the
PATH: `make` in each of those two directories compiles them to SIAL and runs them on the emulator
for their reference outputs. The files it makes are ignored here (`ignore = untracked` for the
submodule).

## Layout

| Directory | Contents |
|---|---|
| `cpu/` | `opc7hpcpu.v`, the pipelined CPU; `opc7hcpu.v`, the reference Harvard OPC7 that runs one instruction at a time; the testbench and the checks (`make` there: traces against the emulator, STORE/OUT against opc7cpu.v, directed hazard tests, random interrupts, random memory waits) |
| `system/` | the FPGA system (`hardware/`: the Verilog; `firmware/`: the boot ROM's assembler; the scripts at the top): CPU, boot ROM with the UART boot loader, instruction and data caches (`opc7_cache.v`, with the write buffer and arbiter in `opc7_memsys.v`; random test `cache_tb.v`) in front of the SDRAM (`sdram_ctrl.v`, simulated with `sdram_model.v`), or block RAM, UART, GPIO, and a 512 x 256 monochrome VGA display (`opc7_video.v`, test `video_tb.v`) (`opc7hsys.v`); `sysrun.sh` builds a BCPL program for it and runs it in simulation; `sysload.py` sends one to the board and `sysboard.sh` runs a set there |
| `software/` | BCPL and assembler software for the system |
| `synthesis/` | resource and Fmax figures for each board (`tangnano20k/`, `ulx3s/`) and the system bitstream build |
| `doc/` | [the system summary](doc/README.md) (its `README.md`: block diagram, I/O registers, phases, status); [`manual.md`](doc/manual.md), the OPC7HP manual, a page for each instruction (made by `gen_manual.py`); `firmware.md`, the firmware guide (every jump block call, CPC style, with BASIC assembler examples); `jumpblock.md`, its design; `basic.md`, OPC7 BASIC; `storage.md`, the SD card and FAT filesystem; `wiring.md`, wiring the VGA and PS/2 keyboard to the Tang Nano 20K; `benchmarks.md` |

## How it grew

The first step, opc7hcpu.v, made these changes to OPC7:

- addition of a separate instruction memory port
- computation of predicates in EAD state only
- no overlapping of FET and EXEC states

Those changes to the state machine make OPC7 execute more cycles, but they simplify the machine
ready for a more generic pipeline. opc7hpcpu.v then overlaps four stages (FD, EA, MEM, EX) with
forwarding, early and predicted jumps, and separate wait inputs for slow memory; see the header of
`cpu/opc7hpcpu.v`.
