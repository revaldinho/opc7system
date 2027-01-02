# A successor to OPC7: design notes

Notes from a discussion on 16/12/2026, for later, with decisions added since (multiply and divide 20/12/2026;
late miss, bytes, the shifter, `BPERM`, predication, registers, layout, the instruction list, flags, formats and opcodes 31/12/2026; conditions 01/01/2027). **Nothing here is built yet.** OPC7 stays as
it is until this is taken up. "Agreed" below means that we both thought it right at the time.

## 1. Aims

- More efficient on this system: the pipelined CPU (`cpu/opc7hpcpu.v`), caches and SDRAM.
- Keep what makes it an OPC: regular instructions, one 32-bit word each, strict field places, r0
  always zero, and an operand made as register + immediate.
- Reuse the system's hardware: the same ports and signal timing, so that the CPU drops into
  `opc7hsys.v`.
- A clean break from OPC7 is fine (no binary or source compatibility), but translating OPC7 code
  should be easy.

## 2. What we measured

Counts of instructions **in the code** (static), not of instructions executed: BASIC (38,500
instructions) and the CLI (18,700), both from our own compiler, and the ROM (2,170, hand written).

| | BASIC | CLI | ROM |
|---|---|---|---|
| Predicated jumps | 5.9% | 5.8% | 10.9% |
| Other predicated instructions | 0.3% | 0.4% | 2.8% |
| Two-operand ALU immediates that fit 12 bits | 99.9% | 99.9% | 97% |
| `mov` immediates that fit 12 bits | 99% | 98% | 80% |
| `ld`/`sto` immediates that fit 12 bits | 100% | 100% | 100% |
| `cmp` and `scmp` | 6.1% | 5.9% | 8.4% (`cmp`) |
| `mov rd, rs` (plain copies) | 8.0% | 7.4% | - |
| Adjacent `mov` + ALU that one three-operand instruction replaces | 0.6% | 0.6% | 2.0% |
| Saved by shifts of n bits | 5.1% | 2.9% | - |
| `ld`/`sto` through r11 (the BCPL stack frame) | 27% | 29% | - |

- The compiler never writes r9 or r10.
- Cycles, from `cpu/count.py` (four test programs, single cycle memory): 1.55 an instruction. The
  largest extras: early jumps 0.16, addresses waiting for an ALU result 0.14, jumps waiting for a
  loaded address 0.10. Stores never waited for flags.
- The system's clock limit is elsewhere: cache hit, freeze, instruction cache address. None of this
  fixes that path.

### Where the time goes now: the baseline

`8queens` in BASIC, simulated as on the Tang (81 MHz, SDRAM, both caches), 100M cycles of steady running,
the board drawing included (16/12/2026):

| | BASIC from our compiler | BASIC by the SIAL route |
|---|---|---|
| Cycles an instruction | 1.96 | 2.69 |
| of which the pipeline itself | 1.41 | 1.62 |
| waiting for the instruction cache | 0.46 (24% of the time) | 1.02 (38%) |
| waiting for data | 0.08 (4%) | 0.05 (2%) |
| On the board | 10 s | 21 s |

The instruction cache is the largest single cost: BASIC is 38,500 words, the cache 4K. The small test
programs hide this (0.2% of their time).

## 3. Target

**Twice the speed of today's OPC7 system (the Tang at 81 MHz), for the system as a whole**, as something
to aim for (agreed 16/12/2026). On real programs: `8queens` and Raytrace in
BASIC, and a BCPL program such as dragoncurves. It should come from the memory system, the code and
the clock together. An estimate for `8queens`, from the baseline; the assumptions are guesses to be tested:

| Step | Assumed | Gain | Running total |
|---|---|---|---|
| ECP5 memory work, OPC7 unchanged | a bigger instruction cache removes 3/4 of its waits | 1.22 | 1.22 |
| New CPU, code | 20% fewer instructions | 1.25 | 1.52 |
| New CPU, pipeline | 1.41 to 1.25 cycles an instruction | 1.11 | 1.69 |
| Clock | 81 to 97 MHz | 1.2 | 2.03 |

- The new CPU is to be judged against OPC7 **on the same board with the same caches**: about 1.4 times
  before the clock, 1.7 with it, by these figures. Twice from the CPU alone would be a stretch.
- The steps overlap. Smaller code misses the cache less (a gain not counted), and a faster clock makes
  each SDRAM wait more cycles (a loss not counted).
- 20% fewer instructions is the least certain. The measurements above account for perhaps half of it
  (shifts, merged pairs, copies); the rest must come from keeping locals in registers.
- The clock depends on the cache hit to fetch path, not on the instruction set, so that is first, on
  the ECP5 with OPC7.

## 4. Agreed

**Three operands.** `rd = rs2 OP (rs1 + imm)`. Still two register reads; rs2 is only needed in EX, so
it can be forwarded late, as rd is now. The merged pairs are few, but a compiler written for it should
also save some of the copies: to be tested.

**No `CMP` or `SCMP`.** A subtract to r0 does it.

**No predicated `LD`, `STO`, `IN`, `OUT`.** Stores, `IN` and `OUT` can't be undone, so they test the
predicate early, with interlocks of their own. A load whose predicate fails can still replace a good
cache line. Compiled code has none; the ROM has four or five.

**Jumps of their own, and no PC in the register file.**

| Instruction | |
|---|---|
| `JP cond, rs1 + imm` | the condition in rd's field |
| `LJP cond, long` | anywhere; today's `lmov pc` |
| `JSR rd, rs1 + imm`, `LJSR rd, long` | unconditional: the ROM uses six different link registers |
| `RTI` | |

- Nothing else writes the PC, so the ALU's result no longer reaches the fetch address.
- r15 becomes an ordinary register, and register reads lose their special case for the PC.
- Nothing we have needs PC-relative jumps or data. `jsr rX, next` gives the PC if it is wanted.
- No jump through memory is needed. Today's `lld pc, vector` (the jump block's slots, the second
  interrupt) has no register to spare, but the vector in RAM can hold an `LJP` instruction instead of an
  address, and the slot be an `LJP` to it. By the pipeline's rules that is 2 + 2 cycles, as `lld pc`'s 4
  now (not simulated). The vectors are then code: whatever changes one (KL SET VECTOR, the CLI restoring
  them, reset and `g`) must invalidate the instruction cache.
- An option: the jump block itself in RAM, called directly, so one `LJP` and about 2 cycles less a call.
  Its entries need fixed places (packs of 32, as the slots): about 300 words rather than 64.
- 16 conditions cover signed and unsigned tests, if sign and overflow are kept apart. Then one `SUB`
  is enough, rather than `USUB` and `SSUB`, and the raw sign is there for differences that wrap.

**Shifts by n.** `rd = rs2 SHIFT (rs1 + imm)`: constant and variable shifts in one form. `ASL`, `LSR`,
`ASR` and `ROR` by 0-31 (`ROL` by n is `ROR` by 32-n; a plain rotate steps through a word's bytes and
leaves it whole), with one-bit `RORC` and `ROLC` through carry for multi-word shifts.

**The shift done in MEM**, the register still written in EX: 4 of the 15 inputs of EX's result mux go
(the shifts; `BEXT` and `BDEP` too, which have since gone, 31/12/2026). The operand is needed a stage sooner: 71% of BASIC's shifts and 60% of
the CLI's use the result just before them, and would stall one cycle with a new forwarding path, or
two without. Shifts are about 2.5% of instructions.

Trial shifters, alone, between registers (three seeds each; no dedicated shifters in either FPGA, but
their wide multiplexers help):

| | Tang LUTs | Tang MHz | ECP5 LUT4s | ECP5 MHz |
|---|---|---|---|---|
| One bit, as now | about 66 | 339-373 | 66 | 339-382 |
| Left only, 0-31 | about 180 | 188-194 | 221 | 170-182 |
| `ASL LSR ASR ROL ROR`, 0-31 | about 330 | 129-144 | 338 | 119-130 |

**Bytes: word addressing, with `LDB` and `STB` (31/12/2026).** Everything stays word addressed: `LD`, `STO`,
jumps, the PC, pointers and stack frames, as OPC and BCPL both have it. Only `LDB rd, rs1, imm` and
`STB rd, rs1, imm` read their address, still `rs1 + imm` from the same adder, as a byte address: byte `EA & 3` of
word `EA >> 2`, as BCPL's `%` defines it (the word address times 4 plus the byte number). `LDB` zero-extends;
`STB` writes the byte alone. There are no halfwords, no signed byte loads, no alignment rules and no scaled
index (no address made from two registers): not a byte-addressed machine like ARM or RISC-V, only enough for
strings and storage. BCPL's `s%i` becomes `asl`, `add`, `ldb` (3 instructions, against 5 on OPC7) and a write
`asl`, `add`, `stb` (3, against about 10); a loop over a string can keep a byte address and step it. The cost:
a 4-bit byte mask in each write buffer entry (the SDRAM's DQM lines, used now for write protection, do it), the
block RAMs' byte write enables for the data cache, the store's byte copied to all four lanes, and a byte
multiplexer on the load data (`LDB` may take a cycle longer before its result is used, rather than slowing every
load). Byte addresses for 1M words need 22 bits of the 32-bit address.

**No `BEXT` or `BDEP`.** `LDB` and `STB` do their work.

**A barrel shifter**, for the shifts by n above (`ASL`, `LSR`, `ASR`, `ROR` by 0-31, in MEM): the trial shifters
show it fits both FPGAs.

**No `BPERM`, to begin with (31/12/2026).** With `LDB`, `STB` and the shifter, nearly all of OPC7's uses become
one instruction: keeping byte 0 (71% of them) is `AND` 255, clearing a byte before a byte store and `BEXT`/`BDEP`'s
work go to `STB` and `LDB`, bytes move with shifts and rotates. What only it would do in one instruction (a middle
byte taken down, a byte of a register cleared, the bytes reversed, which our code never needs: OPC's byte order is
FAT's) is a handful of instructions in 64,000, while it would cost a byte crossbar beside the shifter, another
input to MEM's result, and tests and compiler support. Its opcode is kept free. If the emulator shows hot code it
would help, it comes back in a regular form: `BPERM rd, rs2, rs1, n`, `rd = rs2 BPERM (rs1 + n)`, each octal
digit of the address (bits 11-0) choosing an output byte (0-3 a byte of rs2, 4 zero; 5-7 to be decided), every
digit meaning the same; `rs1 = r0` gives a constant mapping, `n = 0` a run-time one, and a run-time byte index
must be masked to 0-3 (`AND`) first, as the address carries into the next digit.

**No predication (31/12/2026).** Only `JP` has a condition, in its own field; no other instruction is
conditional in the first OPC9 (no `CMOV` or the like), and refinements wait for measurements of OPC9 itself.
In OPC7's compiled code 95% of predicated instructions are jumps (BASIC by CG: predicated jumps 6.0% of its
44,305 instructions, the rest 0.27%; the CLI 5.8% and 0.27%; the hand-written ROM 10.6% and 3.0%). The rest
are almost all truth values, `mov r1,r0`, `cmp`, `z.mov r1,r0,-1`, with runs of one instruction (now and then
two): our compiler does no if-conversion. Without predication a truth value takes a jump round or a few
instructions of arithmetic. In return three bits of every instruction are free, flags are read only by `JP`
(and the carry instructions), and no instruction needs a failed-predicate path or the early tests that
predicated stores had. Predication was part of the earlier OPCs' regularity; the freed bits are to find new
regularities and simplifications of their own.

**16 registers, and layout C (31/12/2026).** The register file stays at 16 entries: r0 is always zero, and r15,
no longer the PC (`JP` has a PC of its own), is an ordinary register. 32 registers were weighed (layouts A and a
fourth, D: a 6-bit opcode, three 5-bit registers and an 11-bit ALU immediate, whose immediates would have fitted:
98% of BASIC's ALU immediates and all its `ld`/`sto` offsets fit 11 bits, most of the rest being OPC7's `movt`
halves, which the long form replaces). They were turned down for the clock: both FPGAs' distributed RAM comes in
16-entry blocks, so 32 entries need a multiplexer after the RAM, on the read of rs1 that feeds the address adder
and the early jump's fetch address, the path OPC9 is to make faster. And our compiler doesn't fill 16: arguments
in r1-r3, temporaries in r1-r4, four register variables in r5-r8, r11-r14 frame, globals, link and stack, with r9
and r10 unused (and r15 now free as well); it lacks register allocation, not registers.

The instruction format is layout C: a 6-bit opcode and three 4-bit register fields, `rd`, `rs2`, `rs1`, leaving
a 14-bit immediate for `rd = rs2 OP (rs1 + imm)`; instructions with two register fields (`LD`, `STO`, `LDB`,
`STB`, `JP`, `JSR`) have an 18-bit immediate, and the long forms (`LMOV`, `LJP`, `LJSR`: an opcode and one 4-bit
field, the register or `LJP`'s condition) 22 bits, 4M words.

**Otherwise OPC7's instructions (31/12/2026).** The instruction list is OPC7's, with the changes above: three
operands, no `CMP` or `SCMP` (a `SUB` to r0), `JP`/`LJP`/`JSR`/`LJSR` for every write to the PC, `LDB`/`STB` and
no `BEXT`, `BDEP` or `BPERM`, shifts by n, and no `MULSTEP` or `DIVSTEP` (already gone from OPC7: the
multiply/divide unit). `LMOV` (22 bits, sign extended) and `MOVT` (a register's top half, so that `LMOV` and
`MOVT` make any 32-bit constant) stay instructions. `MOV` and `NOT` are not opcodes but assembler aliases (or
macros): `mov rd, rs, imm` is `add rd, r0, rs, imm`, and `not rd, rs` is `xor rd, rs, r0, -1`.

**No `PUSH` or `POP` (31/12/2026).** Compiled code never uses them: the CG compiler addresses its frames through
r11 with offsets, and only the syslib's helpers and the ROM use the stack (r14). For n registers the stack is
adjusted once and the registers stored or loaded with offsets, n + 1 instructions:
`add r14, r0, r14, -3`; `sto r13, r14, 1`; `sto r5, r14, 2`; `sto r6, r14, 3`. A single register costs
two, as OPC7's `PUSH` macro does now (and that macro's store, using r14 just after the `mov` that changes it,
stalls: the compiler's README puts `__div4` and `__mod4`'s at about 1% of the SIAL route). An instruction that
wrote both a register and memory, or a state machine to sequence several, would break the pipeline's one
write an instruction.

**The PSR and flags (31/12/2026).** In OPC7's compiled code a conditional jump's flags come from a compare
almost every time (BASIC by CG, 2,607 conditional jumps: `cmp` 61.8%, `scmp` 37.4%, anything else 0.8%; the CLI
the same; the ROM `cmp` 64%, `sub` 14%, `and` 10% for bit tests, `lld` 5.5%, `mov` 3.4%), with the conditions
`nz` and `z` about 60%, `mi` and `pl` about 38% (half of them after `scmp`) and `c`, `nc` about 1%. So:
- **Only the ALU sets flags.** `ADD` and `SUB` (the compare is a `SUB` to r0) set V, S, C and Z; `AND`, `OR`
  and `XOR` set S and Z (bit tests); the barrel shifts (`ASL`, `LSR`, `ASR`, `ROR`) set S and Z and
  leave C and V unchanged, whatever the amount, 0 included (02/01/2027: so a shift of 0 needs no rule of its own
  and the shifter no second selection for the last bit out; ARM and x86 leave C unchanged only for a shift of 0,
  the 68000 clears it, the RISCs have no shift flags); `RORC` and `ROLC` set C, S and Z. Loads, `LDB`, `IN`,
  `LMOV`, `MOVT` and `JSR`'s link set none, nor do stores, `OUT` and jumps. Compiled code loses nothing; the
  ROM's tests straight after a load or move (about 9% of its conditional jumps) gain a compare. The cache's
  load data no longer feeds zero detection and the PSR, and the flags come from one place, the ALU in EX.
- **Sixteen conditions in `JP`'s field**, as ARM's, V kept apart: `Z`, `NZ`, `C`, `NC`, `MI`, `PL`, `V`,
  `NV`; unsigned `HI`, `LS`; signed `GE`, `LT`, `GT`, `LE` (from S XOR V, and Z); always; and one spare
  (never, or kept for later). No `SCMP`: a `SUB` then `LT` does it, and `GT` and `LE` let a constant be
  compared without swapping the operands.
- **The PSR** keeps V, S, C, Z, EI and SWI; `GETPSR` and `PUTPSR` stay, and `GETPSR` no longer needs OPC7's
  V in bit 31 (for `mi.` to test it), as `JP V` does that. An interrupt saves the PC and the PSR and `RTI`
  restores them, as in OPC7.
- **No `ADC` or `SBC` in the first version.** The adder has a carry in already, so each would cost only an
  opcode, and they would make a 64-bit add two instructions rather than three and a jump, but the counts
  show little call (C tested in about 1% of compiled code's jumps; multiplying is the co-processor's):
  measured on OPC9 before adding.

**Instruction formats (31/12/2026).** Every format has a 6-bit opcode and fields in fixed places, the immediate
always ending at bit 0 and sign-extended from its top bit; the address or operand is always `rs1 + imm`:

```
31-26   25-22     21-18  17-14  13-0
opcode  rd/cond   rs1    rs2    imm14      three-operand
opcode  rd/cond   rs1    imm18             two-register
opcode  rd/cond   imm22                    long
```

- **rd is only ever written, rs1 and rs2 only ever read**, so the register file's read addresses come straight
  from fixed bits, without OPC7's multiplexer choosing rd for a store's data. (`JP`'s condition sits in rd's
  place and is not a register.)
- **Three-operand**, `rd = rs2 OP (rs1 + imm14)`: `ADD`, `SUB`, `AND`, `OR`, `XOR`; the shifts, rs2 the value
  and `rs1 + imm` the amount. Stores take their data from rs2, rd unused: `STO rs2, rs1, imm` (mem[rs1 + imm]
  ← rs2), `STB` (a byte address) and `OUT`. Their offsets are 14 bits (all of BASIC's and the CLI's fit 11).
- **Two-register**, rd and `rs1 + imm18`: `LD`, `LDB` (a byte address), `IN`; `JSR rd, rs1, imm` (the link in
  rd); `JP cond, rs1, imm` (returns, `JP` always to `r13 + 0`, and jump tables).
- **Long**, one field and 22 bits: `LMOV rd, imm` (sign extended), `LJP cond, imm` (absolute, 4M words),
  `LJSR rd, imm`, `LLD rd, imm` (rd ← mem[imm]).
- **Exceptions**, each to be reviewed once a system works, and undone if it puts logic on a critical path:
  - `MOVT rd, rs1, imm18`: rd ← {imm[15:0], rs1[15:0]}, the immediate placed, not added. A constant is
    `lmov rd, c`; `movt rd, rd, c >> 16`, as on OPC7. (Otherwise a three-operand `MOVT`, rd ← {(rs1 +
    imm)[13:0], rs2[17:0]}, which keeps the rule but splits a constant at bit 18.)
  - `LSTO rd, imm22`: mem[imm] ← rd, the one instruction that reads rd's field (the long format has no
    other). Kept, with `LLD`, for completeness; the ordinary loads and stores reach system space anyway, as
    `r0` plus a negative offset wraps on the 20-bit address port (`LD`: 0x00000-0x1FFFF and 0xE0000-0xFFFFF;
    `STO`: 0x00000-0x01FFF and 0xFE000-0xFFFFF).
  - `RORC`, `ROLC`: one place through carry, rs1 and the immediate unused. `RTI`: no operands. `GETPSR rd`:
    rs1 and the immediate unused. `PUTPSR rs1, imm`: PSR ← rs1 + imm, rd unused. (No `HALT`: below.)

**Opcode numbering (31/12/2026).** 28 instructions of 64. The opcode's bits are the decode signals: bits 5-4
the format, and with it the immediate's width and whether flags are set; then the unit.

| Bits 5-4 | Group | Immediate | Flags | Writes rd |
|---|---|---|---|---|
| `00` | ALU, three-operand | 14 | set | always |
| `01` | stores, three-operand (no rd) | 14 | no | never |
| `10` | two-register | 18 | no | per instruction |
| `11` | long | 22 | no | per instruction |

| Opcode | | Opcode | | Opcode | | Opcode | |
|---|---|---|---|---|---|---|---|
| `00 0000` | `ADD` | `00 1000` | `ASL` | `10 0000` | `LD` | `11 0000` | `LLD` |
| `00 0001` | `SUB` | `00 1001` | `LSR` | `10 0001` | `LDB` | `11 0011` | `LSTO` |
| `00 0010` | `AND` | `00 1010` | `ASR` | `10 0010` | `IN` | `11 0100` | `LJP` |
| `00 0011` | `OR` | `00 1011` | `ROR` | `10 0100` | `JP` | `11 0101` | `LJSR` |
| `00 0100` | `XOR` | `00 1100` | `RORC` | `10 0101` | `JSR` | `11 1000` | `LMOV` |
| `00 0101` | (`ADC`) | `00 1101` | `ROLC` | `10 1000` | `MOVT` | | |
| `00 0110` | (`SBC`) | `01 0000` | `STO` | `10 1100` | `GETPSR` | | |
| `00 0111` | (`BPERM`) | `01 0001` | `STB` | `10 1101` | `PUTPSR` | | |
| | | `01 0010` | `OUT` | `10 1110` | `RTI` | | |

The others are free; the bracketed ones are kept for instructions that may come back.
- In the ALU group bit 3 is the unit: `00 1xxx` the shifter in MEM, `00 0xxx` the adder and logic in EX.
- A long form is its two-register partner with bit 4 set (`LD`/`LLD`, `JP`/`LJP`, `JSR`/`LJSR`,
  `MOVT`/`LMOV`), so a jump is bit 5 set with bits 3-1 `010`, and a load bit 5 with bits 3-1 `000`, in either
  format.
- Memory and I/O line up: `LD`, `LDB`, `IN` and `STO`, `STB`, `OUT` have bits 1-0 `00`, `01`, `10`, so bit 0 is
  a byte and bit 1 the I/O space.
- `ADD` is opcode 0, so an all-zero word is `add r0, r0, r0, 0`: nothing changes but the flags (Z set), as
  OPC7's all-zero `mov r0, r0`.

**Condition numbering (01/01/2027).** `JP`'s and `LJP`'s 4-bit condition field: always is 0, and each
condition is paired with its opposite, so bit 0 inverts the test (eight conditions computed, then XORed with
bit 0; the names pair the same way, `z`/`nz`, `c`/`nc`, `v`/`nv`; ARM pairs them the same way but puts always at 14):

| Code | | Code | | Code | | Code | |
|---|---|---|---|---|---|---|---|
| 0 | `al` | 4 | `c` | 8 | `v` | 12 | `ge` |
| 1 | (never, spare) | 5 | `nc` | 9 | `nv` | 13 | `lt` |
| 2 | `z` | 6 | `mi` | 10 | `hi` | 14 | `gt` |
| 3 | `nz` | 7 | `pl` | 11 | `ls` | 15 | `le` |

In the assembler the condition may be left out, meaning always: `jp r13` is `jp al, r13, 0`, the field all
zero. Targets are absolute (`rs1 + imm`, or `LJP`'s 22 bits); `jp cond, r0, label` reaches 0x00000-0x1FFFF
and 0xE0000-0xFFFFF, and the assembler uses `ljp` beyond that. The long forms' 22 bits are an unsigned address for
`LJP`, `LJSR`, `LLD` and `LSTO` (0-0x3FFFFF), and a signed value only for `LMOV` (-0x200000 to 0x1FFFFF). The assembler rejects the spare condition. Examples: `jp lt, r0, 0x2040` is `0x93402040`,
`ljp z, 0x12345` `0xD0812345`, `jsr r13, r4, 0` `0x97500000`, `ljsr r13, 0x3000` `0xD7403000`, `jp r13`
`0x90340000`. `MOVT`'s immediate bits 17-16 are unused: the assembler requires them zero and the hardware
ignores them (`lmov r1, 0x5678`; `movt r1, r1, 0x1234` are `0xE0405678`, `0xA0441234`).

**No `HALT`: an `OUT` to I/O port 0x34 (31/12/2026).** Halting is the system's: an `OUT` to 0x34, beside the
system's control registers at 0x30-0x33, which the system never acknowledges, holding the I/O wait (`dwait`)
for ever. The CPU stalls in it as for any slow device, and as the stalled `OUT` never completes no interrupt is
taken: the halt lasts until reset. The CPU needs no halt logic; `hlt` comes from the system's I/O decoder
(`opc7hsys`), for the testbench to end the simulation, a board to light its LED, and an emulator to stop, the
platform deciding as OPC7's `__plat_exit` does now.

**The pipeline: five stages (31/12/2026).** OPC7HP (`cpu/opc7hpcpu.v`) has four: the fetch address goes to the
instruction cache in the cycle before FD (not a stage of its own), FD receives and decodes the word, EA reads
the registers and adds `src + imm` (loads and stores present their address; stores and `OUT` act as they leave
EA; early jumps redirect from its adder), MEM receives load data, EX tests the predicate and does the ALU, the
flags and the register and PC writes. OPC9's is to have five, FETCH, DECODE, EA, MEM, EX:
- **FETCH** is the new front end, the two-entry fetch buffer with the decision to fetch made from registers (the
  `FETCH2` trial's extra stage lost clock because the fetch address loop stayed as it was; this is meant to
  break that loop).
- **EA** keeps the address adder and the early jumps (`JP`, `LJP`, `JSR`, `LJSR` from its adder).
- **MEM** gains the barrel shifter (rs2 needed a stage earlier than the ALU needs it) and `LDB`'s byte
  multiplexer.
- **EX** keeps the adder and logic, the flags, the register write and a conditional `JP`'s test (or a predicted
  one's confirmation); no predicate test, no shifts.
- Interrupts are not a stage: one is taken as an instruction completes in EX, the younger ones cancelled.

The ISA emulator doesn't depend on any of this.

## 5. Open questions

**Predication:** dropped, 31/12/2026 (section 4), and the layout chosen from these: C (section 4).

| Layout (opcode, registers) | ALU immediate | Two-register immediate (`LD`, `STO`, `JP`) | Long form |
|---|---|---|---|
| A: 5, three of 5 (32 registers) | 12 | 17 | 22 bits, 4M words |
| B: 5, three of 4 | 15 | 19 | 23 bits, 8M words |
| C: 6, three of 4 | 14 | 18 | 22 bits, 4M words |

- C was the suggestion here: the instructions discussed, byte loads and stores included, already come to
  32 with `MOV` (`ADD` to r0) and `NOT` (`XOR` with -1) dropped (now assembler aliases: section 4).
- A doubles the register file's RAM and puts a multiplexer before the address adder. Our compiler
  doesn't fill 16 registers: it lacks register allocation, not registers.
- (Had predication stayed: 3 + 5 + three of 4 leaves a 12-bit immediate, and the predicate `001` (never)
  can select a second page of 32 unpredicated instructions; `000` is always.)

**Bytes and `BPERM`:** settled 31/12/2026 (section 4). The two ways considered were word access only with `BEXT`
and `BDEP` (nothing changing in the caches, the write buffer or the address path), and byte loads and stores; the
awkward part of the second, BCPL's `s%i` being a word pointer and a byte index, is met by `LDB` and `STB` taking a
byte address made by `asl` and `add`, rather than an address adder for two registers.

**Address width.** Keep the 20-bit address port, as a parameter. A wider one changes the cache tags
and the memory map.

**Multiply and divide: in the core, or in a co-processor?** (Added 17/12/2026.) The successor targets
FPGAs, so it should use their DSP blocks: an FPGA's DSP blocks are wasted if left unused, so even a
small gain from them is worth having. The two options:

1. *In the core.* A full 32-bit `MUL` (low word only) taking two cycles, MEM and EX, keeping
   `DIVSTEP`; the DSP blocks don't help with division.
   - In the trial of 13/11/2026 on OPC7, a `MUL` in EX cost 22% of Fmax, one registered from MEM
     28%, and one holding EX for a second cycle 3%. The 28% probably came from forwarding: MEM gets
     its operands late. If a `MUL` instead waits in EA for its operands, as an address does, the DSP's
     inputs come from registers, its own pipeline registers end MEM, and EX only adds the partial
     products. On the ECP5, the low 32 bits need three 18 x 18 multipliers (of 156).
   - `DIVSTEP` costs little: a small subtractor beside the ALU, exact quotient and remainder, no
     extra state. It is slow, about 40 cycles for a 32-bit divide. With a fast `MUL`, software could
     use Newton-Raphson: a reciprocal from a small table, two multiply steps and a correction, about
     20-25 cycles. It helps BASIC's real division most, the clearest hotspot in its profiles.
   - Hardware alternatives seem not worth it: a radix-4 `DIVSTEP` lengthens EX's adder path, and a
     divider beside the pipeline adds hazards and state.
2. *Neither in the core* (the user's suggestion): no `MUL`, `MULSTEP` or `DIVSTEP`, and a
   co-processor in the I/O space using the DSP blocks.
   - The core is simpler and its ALU shorter. The Fmax gain itself is small: adding `MULSTEP` and
     `DIVSTEP` cost the Tang's CPU about 3% (112.8 to 109.9 MHz), and the system's slowest paths are
     in the memory system, which the successor is expected to improve anyway.
   - The co-processor can take its time and still win: a pipelined multiply, a 32-cycle divider,
     later floating point. A dozen cycles beats `MULSTEP`'s 32-40 and `DIVSTEP`'s 40 or so. Floating
     point would help BASIC most: real arithmetic and its multiply library were about 35% of the
     raytracer's time (profile of 12/12/2026), so even an instant co-processor gives about 1.5x
     there at most.
   - Access: `OUT` the operands, `OUT` the operation, `IN` the result. The system holds the `IN`
     with `dwait` until the result is ready, which the CPU already handles, so the CPU needs no change.
     That costs three or four instructions an operation, plus the latency; the co-processor should
     keep its operands, so that later operations can reuse them.
   - Interrupts: a handler that uses the co-processor in the middle of a program's sequence would
     spoil it. Either handlers don't use it (a firmware rule), or it has state a handler can save.
   - Without a co-processor, software falls back to shift-and-add loops, three or four times
     slower than `MULSTEP`.

   **Next:** since it needs no CPU change, build the co-processor as an I/O device on the present
   system (OPC7HP on the ULX3S), with a DSP multiply and a 32-cycle divider first, and measure it on
   real programs before deciding.

   **Done (20/12/2026): option 2.** The co-processor (`system/hardware/opc7_mdc.v`, I/O 0x90-0x9F) has
   a 2-cycle multiply on four 18 x 18 DSPs, and a divider that runs in the background with early
   termination: 6 cycles plus the quotient's bits rounded up to a byte, 15 on average. Suite cycles fell by
   18% (geometric mean); `muldiv`-heavy programs ran 2.4-3x faster. On the ULX3S it costs no clock
   (16 seeds at 60 MHz: median 64.3 MHz against 62.5). On the Tang it first cost about 5 MHz (median 79,
   6 of 16 seeds meeting 81). `MULSTEP` and `DIVSTEP` were taken out of OPC7, which the unit replaces, so
   OPC7 now has neither, the same as the successor; that alone gave the Tang nothing reliable (one build
   met 81 in 28 of 32 runs, the same logic written differently in 4). What did: EA's and MEM's register
   fields no longer zeroed into the flip-flops (yosys made them synchronous resets, which on Gowin
   override the enable, putting the fetch's take signal on the reset pins), and yosys's LUT mapping for
   delay without area recovery (`synthesis/abc9_delay.scr`). Then 31 of 32 Tang runs met 81 (medians 87.5
   with the box, 88.2 without; best 94.1), and the ULX3S's median rose to 66.4.

**Speed: the fetch loop.** (17/12/2026, measured on the ULX3S at 60 MHz, 16 seeds a build; the trial,
`FETCH2` in `cpu/opc7hpcpu.v`, was not kept in the repository.) An extra fetch stage, FX, between the instruction port
and decode, passed every CPU test (hazards, 13 programs, 101 runs with random waits, 60 with random
interrupts) and cost 7-12% more cycles on them (single-cycle memory: the worst case). But it lowered
Fmax: median 57.6 MHz against 62.8 without it (both caches' tags in distributed RAM). It removes the
block RAM -> way select -> decode path, but what is left is the loop that chooses the next fetch
address: a cache's wait, a redirect from EX, or an early jump's target from EA's adder, to the
instruction cache's address (and, with tags in distributed RAM, their read). FX makes that loop a
little longer (fetching also depends on FX being full). With a registered wait as well (a stand-in
for taking a miss a cycle later) the early-jump path, register file -> EA adder -> fetch address,
became the limit: no better. Getting past about 63 MHz needs all of: the decision to fetch made from
registers (a two-entry buffer in place of FX), early jumps taken from a register a cycle later, and
the late miss; each costs cycles on jumps or misses. That is a fetch-unit design, better done in the
successor from the start than added to OPC7HP. Its 2x target should be measured against OPC7HP as it
is (with any such change counted as the successor's).

Since then (18-19/12/2026), in OPC7HP:
- **The waits no longer steer the fetch address** (c176451): it is chosen from the moves the stages
  would make if both waits were low, and the waits only decide which registers change (a sequential
  fetch already made is repeated if FD didn't move). Cycles +0.7%. That removed the wait from the
  address path; the slowest paths now run from a cache's tag RAM through the hit and the wait to the
  pipeline registers' enables (and, on the Gowin, their synchronous resets).
- **Early jumps** were measured, not changed: taking every jump from EX instead (no EA adder on the
  fetch path) gave 5.6% more Fmax on the ULX3S but 14% more cycles (6-21% on the 13 CPU tests).
- **Placement** matters as much as logic: on both FPGAs the seeds' logic delays are nearly equal and
  the routing decides the spread. A placement box for the CPU, caches and memory system (`region.py`,
  823b116 and eb7ea42) raised the medians: the ULX3S 59.4 to 61.3 MHz, the Tang Nano 83.9 to 86.4.
- **The ULX3S's 8K caches** (61b6db8) cost no clock once the write buffer's staging register lost its
  enable: a median of 62.5 MHz with the SD card. The 8K data cache's 3.5% fewer cycles are conflicts
  (a 2-way 4K does as well); on the Tang Nano the 2-way data cache's second tag compare cost 8% of
  Fmax, more than its 4.2%.
- **The Tang Nano is now sensitive to synthesis:** registering the instruction cache's LRU update took
  its write enable off the slowest path, yet yosys mapped the untouched tag-to-EA path into more LUTs
  and the median fell from 86.4 to 79.6. A successor's critical paths should be short by design, not
  by placement or mapping luck: the tag compare and wait feeding few registers, ideally through a
  registered stage.

**Late miss: deferred to the successor (31/12/2026).** Taking a cache miss a cycle later (assume a hit, find the
miss from a registered wait, replay) is not to be added to OPC7HP. The Tang Nano mock-ups of 06/12/2026 gave
medians of 85.0 MHz (2-way) and 88.4 (direct mapped) against 82.7, but since then the box and the EA and delay
mapping fixes have raised the Tang's median to about 87.5 without it, and on the ULX3S the limit is the
instruction word's block RAM, the way select and decode, which a late miss alone doesn't touch. The replay would
meet early jumps, waits that only gate enables (c176451) and the jump-shadow store fix (e88a101) at once: much
risk for perhaps one PLL step on the Tang. It belongs in the successor's fetch unit with the two-entry buffer
and registered early jumps, and so does the SDRAM controller path fix worked out with it (a registered write
buffer head, the open row in flip-flops: described in `synthesis/tangnano20k/README.md`, "Taking a cache miss a
cycle later").

## 6. Translating OPC7 code

| OPC7 | Becomes |
|---|---|
| `add rd, rs, imm` | `add rd, rd, rs, imm` |
| `mov rd, rs, imm` | `add rd, r0, rs, imm` |
| `cmp ra, rs, imm` | `sub r0, ra, rs, imm` |
| `lsr rd, rs` | `lsr rd, rs, r0, 1` (a run of them: one shift) |
| `lmov pc, x`; `mov pc, r13` | `ljp x`; `jp r13` |
| `lld pc, x` | `ljp x`, with an `ljp` instruction stored at `x` |
| `add pc, r4, table - PC` | `lmov`, `add`, `jp` |
| a predicated `ld` or `sto` | a jump around it |
| an immediate too long for its field | a constant loaded first |

Flags need care: code that relies on those `mov` sets, or on `add pc` and the like leaving them alone.

## 7. Where to start

1. An emulator and assembler for it, and a version of our compiler (`compiler/bcplcgopc7.b`).
   Then (the user's plan, 31/12/2026) a simple core that is not pipelined, as `cpu/opc7hcpu.v` is for OPC7HP
   (96 lines): the one-page version that makes OPC9 a member of the OPC family, and the reference the
   pipelined one is checked against.
2. Count instructions **executed**, and memory traffic, for one change at a time: three operands,
   shifts, byte access each way, predication.
3. Separately, try keeping more locals in registers, r9 and r10 first. That can be tried on OPC7 as it
   is, and may gain more than any change of encoding.

   **Tried 31/12/2026 on OPC7, not kept:** six register variables in r5-r10 (the CG compiler's `nvregs` 4 to 6;
   the OPC runtime's stack snapshot and heap pointer, which lived in r9 and r10, moved to memory; the ROM's
   routines already saved r9 and r10). All 88 system programs that pass did so both ways, at 0.25% fewer
   cycles (geometric mean) for 0.25% more code: the sorts 3-4% faster, the Mandelbrot programs 2%, but BASIC's
   session 0.3% slower and 0.8% larger, as every function with a fifth or sixth variable saves and restores it.
   Keeping r9 and r10 for locals with more than 40 weighted uses (8 a use in a loop) gave 0.11% fewer cycles,
   BASIC still 0.16% slower. BASIC's frame loads and stores (25% of its instructions) are mostly not locals
   kept in the frame for want of a register: 56% are locals and temporaries in r1-r4 stored and loaded around
   calls or used once or twice, 26% register variables saved and restored (the restore repeated at each
   return), 12% the link, 6% arguments 1-3 stored. A register variable costs a save and a restore, as much as
   such a local's store and load. So the gain is in allocation by live range, short-lived locals in registers
   that calls are not expected to keep and need no saving when not live across one, not in more registers
   kept across calls: work for OPC9's compiler, with 16 registers enough for it.
4. Only then the Verilog, starting from `opc7hpcpu.v`.
