'''opc7sched.py in.s [out.s] - a basic-block instruction scheduler for the OPC7 assembler from
bcplcgopc7.b (02/12/2026), for opc7hpcpu.v's pipeline: the compiler's output in, the same
instructions reordered out (to out.s, or stdout), before sial2opc.py -a links it.

opc7hpcpu.v makes an instruction wait until 3 cycles after the instruction that wrote a register
it needs early: a source register when there is a non-zero immediate, a memory access or a bperm,
and a store's data. The code generator writes each value just before its use (x := e is the value
then its store), so these stalls are a fifth of its code's cycles. Within each basic block this
reorders the instructions, keeping every dependency, so that values are made earlier and stores
done later where the block allows.

Blocks end at labels, directives and comments (lines starting ##), data (WORD...), and at
instructions that are not moved: jumps (anything writing pc), calls (jsr, ljsr), I/O (in, out),
halt, rti and the PSR instructions. These stay where they are, with the whole block before them.

Dependencies within a block:
- registers: a read after a write, a write after a read, a write after a write (r0 and pc aside);
  a predicated instruction also reads its destination (it may leave it unchanged)
- memory: loads may pass loads; a store and any other access stay in order unless both are
  ld/sto through r11 (the frame) or r12 (the globals) with integer offsets, that register not
  written between them in the original order, and the offsets differ
- flags: nearly every instruction sets them (all but sto, lsto, out), so they are a resource only
  where they are read: by a predicated instruction, rol, ror, mulstep and divstep, and at the
  block's end (they may be live after it). A reader keeps its writer before it, no other writer may
  come between them, and the block's last writer stays last.

The order: list scheduling with opc7hpcpu.v's timing (cycles from the pipeline model in
sial_machine/cycles/opc7cyc.py, variant "now"): each step issues, of the instructions whose
dependencies are done, the one that can issue earliest, ties to the original order.
'''
import re

OPS = "mov movt xor and or not cmp sub add bperm ror lsr jsr asr rol mulstep halt rti putpsr getpsr bext bdep scmp divstep out in sto ld ljsr lmov lsto lld".split()
LONG = {"ljsr", "lmov", "lsto", "lld"}
BARRIER = {"jsr", "ljsr", "halt", "rti", "putpsr", "getpsr", "in", "out"}
READS_D = {"movt", "xor", "and", "or", "cmp", "scmp", "sub", "add", "mulstep", "divstep", "bext", "bdep"}
READS_C = {"rol", "ror", "mulstep", "divstep"}
NO_FLAGS = {"sto", "lsto", "out"}
INSN = re.compile(r'^\s+(?:(1|0|z|nz|c|nc|mi|pl)\.)?([a-z]+[0-9]*)\s+(.*)$')
REG = re.compile(r'^(r\d+|pc|psr)$')


def regno(s):
    s = s.strip()
    return 15 if s == 'pc' else 0 if s == 'psr' else int(s[1:]) if REG.match(s) else None


class Insn:
    def __init__(self, i, text, pred, op, ops):
        self.i, self.text, self.op = i, text, op
        self.pred = pred not in (None, '', '1')
        long_ = op in LONG
        self.d = regno(ops[0]) if ops else None
        self.s = None if long_ or len(ops) < 2 else regno(ops[1])
        imm = ops[1] if long_ and len(ops) > 1 else ops[2] if len(ops) > 2 else None
        self.imm = imm.strip() if imm is not None else None
        self.immnz = self.imm is not None and self.imm not in ('0', '0x0', '0x0000', '-0')
        self.store = op in ('sto', 'lsto')
        self.load = op in ('ld', 'lld')
        self.mem = self.store or self.load
        # registers read and written
        r = set()
        if self.s: r.add(self.s)
        if self.store and self.d: r.add(self.d)
        if op in READS_D and self.d: r.add(self.d)
        w = set()
        if not self.store and op not in ('cmp', 'scmp') and self.d: w.add(self.d)
        if self.pred: r |= w
        self.reads, self.writes = r - {0}, w - {0}
        self.rflags = self.pred or op in READS_C
        self.wflags = op not in NO_FLAGS
        # a memory slot known not to alias another: (base register, offset)
        self.slot = None
        if op in ('ld', 'sto') and self.s in (11, 12):
            try:
                self.slot = (self.s, int(self.imm, 0) if self.imm is not None else 0)
            except ValueError:
                pass
        # when it needs its registers (opc7hpcpu.v): a source early if there is a non-zero
        # immediate, a memory access or a bperm; a store's data
        self.early = set()
        if self.s and self.s != 15 and not long_ and (self.immnz or self.mem or op == 'bperm'):
            self.early.add(self.s)
        if self.store and self.d: self.early.add(self.d)
        self.early.discard(0)


def parse(line, i):
    t = re.sub(r'#.*', '', line.rstrip('\n'))
    m = INSN.match(t)
    if not m or m.group(2) not in OPS:
        return None
    ops = [o for o in m.group(3).split(',')]
    return Insn(i, line, m.group(1), m.group(2), ops)


def fixed(ins):
    return ins.op in BARRIER or 15 in ins.writes or ins.d == 15


def schedule_block(block):
    n = len(block)
    if n < 2:
        return block
    preds = [set() for _ in range(n)]
    # registers
    for j in range(n):
        for i in range(j):
            a, b = block[i], block[j]
            if (a.writes & b.reads) or (a.reads & b.writes) or (a.writes & b.writes):
                preds[j].add(i)
    # memory
    ver = {11: 0, 12: 0}
    vers = []
    for x in block:
        vers.append(dict(ver))
        for r in (11, 12):
            if r in x.writes: ver[r] += 1
    for j in range(n):
        b = block[j]
        if not b.mem: continue
        for i in range(j):
            a = block[i]
            if not a.mem or (a.load and b.load): continue
            if a.slot and b.slot and a.slot[0] == b.slot[0] and vers[i][a.slot[0]] == vers[j][b.slot[0]] \
                    and a.slot[1] != b.slot[1]:
                continue
            preds[j].add(i)
    # flags: each reader's writer, and no writer between them; the last writer last
    last = None
    for j, b in enumerate(block):
        if b.rflags:
            if last is not None:
                preds[j].add(last)
                for k in range(n):
                    if k not in (last, j) and block[k].wflags:
                        if k < last: preds[last].add(k)
                        elif k > j: preds[k].add(j)
                        else: preds[j].add(k)   # between them already: keep it so
        if b.wflags:
            last = j
    if last is not None:
        for k in range(n):
            if k != last and block[k].wflags: preds[last].add(k)
    # list scheduling with the pipeline's timing
    wr = {}
    prev = -1
    done, out = set(), []
    while len(out) < n:
        best = None
        for j in range(n):
            if j in done or not preds[j] <= done: continue
            g = prev + 1
            for r in block[j].early:
                g = max(g, wr.get(r, -9) + 3)
            if best is None or g < best[0]:
                best = (g, j)
        g, j = best
        done.add(j); out.append(block[j]); prev = g
        for r in block[j].writes: wr[r] = g
    return out


def schedule(lines):
    '''the lines of an assembler file, each basic block's instructions reordered'''
    out, block = [], []
    def flush():
        out.extend(x.text for x in schedule_block(block))
        block.clear()
    for i, line in enumerate(lines):
        ins = parse(line, i)
        if ins is None or fixed(ins):
            flush()
            out.append(line)
        else:
            block.append(ins)
    flush()
    return out


if __name__ == '__main__':
    import sys
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = schedule(open(sys.argv[1]).readlines())
    if len(sys.argv) > 2:
        open(sys.argv[2], 'w').writelines(out)
    else:
        sys.stdout.writelines(out)
