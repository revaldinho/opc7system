# A successor to OPC7: design notes

Notes from a discussion on 16/12/2026, for later. **Nothing here is decided or built.** OPC7 stays as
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
(the shifts, `BEXT`, `BDEP`). The operand is needed a stage sooner: 71% of BASIC's shifts and 60% of
the CLI's use the result just before them, and would stall one cycle with a new forwarding path, or
two without. Shifts are about 2.5% of instructions.

Trial shifters, alone, between registers (three seeds each; no dedicated shifters in either FPGA, but
their wide multiplexers help):

| | Tang LUTs | Tang MHz | ECP5 LUT4s | ECP5 MHz |
|---|---|---|---|---|
| One bit, as now | about 66 | 339-373 | 66 | 339-382 |
| Left only, 0-31 | about 180 | 188-194 | 221 | 170-182 |
| `ASL LSR ASR ROL ROR`, 0-31 | about 330 | 129-144 | 338 | 119-130 |

## 5. Open questions

**Is predication worth keeping at all?** With jumps of their own, it would be almost idle. Against
dropping it: it is part of OPC7's character, and a compiler might use it for short `IF`s, which ours
doesn't try. Test that before deciding.

**If it goes, three bits are free:**

| Layout (opcode, registers) | ALU immediate | Two-register immediate (`LD`, `STO`, `JP`) | Long form |
|---|---|---|---|
| A: 5, three of 5 (32 registers) | 12 | 17 | 22 bits, 4M words |
| B: 5, three of 4 | 15 | 19 | 23 bits, 8M words |
| C: 6, three of 4 | 14 | 18 | 22 bits, 4M words |

- C is the suggestion here: the instructions discussed, byte loads and stores included, already come to
  32 with `MOV` (`ADD` to r0) and `NOT` (`XOR` with -1) dropped.
- A doubles the register file's RAM and puts a multiplexer before the address adder. Our compiler
  doesn't fill 16 registers: it lacks register allocation, not registers.
- If predication stays: 3 + 5 + three of 4 leaves a 12-bit immediate, and the predicate `001` (never)
  can select a second page of 32 unpredicated instructions. (`000` is always.)

**Bytes: unresolved.** Two ways:

1. *Word loads and stores only, with `BEXT` and `BDEP`*, as now. Nothing changes in the caches, the
   write buffer or the address path.
2. *Byte loads and stores.* Fewer instructions for strings, but:
   - the write buffer needs a mask for each byte (the SDRAM has them: write protection uses them for
     whole words), and the data cache a way to write one byte;
   - the address is awkward. BCPL's `s%i` is a word pointer and a byte index, so
     `(rs1 << 2) + rs2` suits it, but breaks the `rs1 + imm` rule. A byte address in a register keeps
     the rule and costs an instruction or two to make.

**`BPERM`** can probably go either way. About 88% of its uses in BASIC and the CLI become one
instruction: `AND` with 255 or -256, or a shift by 8, 16 or 24. Some of the rest clear one byte of a
word for a byte store. With way 1, check what those would cost without it.

**Address width.** Keep the 20-bit address port, as a parameter. A wider one changes the cache tags
and the memory map.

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
2. Count instructions **executed**, and memory traffic, for one change at a time: three operands,
   shifts, byte access each way, predication.
3. Separately, try keeping more locals in registers, r9 and r10 first. That can be tried on OPC7 as it
   is, and may gain more than any change of encoding.
4. Only then the Verilog, starting from `opc7hpcpu.v`.
