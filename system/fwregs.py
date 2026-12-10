#!/usr/bin/env python3
'''fwregs.py [loader.lst] - which registers each firmware call changes, found from the ROM itself
(10/12/2026), for doc/firmware.md's entries.

Every path from a slot's routine is followed through the ROM's words, decoded: a register is changed
if some path writes it and doesn't put it back before the return (`mov pc, r13`): from the stack word
that a `sto rX, r14, k` saved it in while it still held the caller's value, r14's moves followed.
A call or a jump to a ROM address (jsr, ljsr, mov pc / lmov pc) is followed into the routine called, recursively; a slot's
`lld pc, JV + k` is followed to its routine at reset (jb_defaults), so a replacement routine set by
KL SET VECTOR must keep to the registers its call's entry gives. A jump this can't follow (through a
register or a table) gives up: r1-r7, the general rule, unless INDIRECT below names its targets.
Internal routines may have their own link register (`jsr r5, r0, x` ... `mov pc, r5`), or a copy of
r13 (`mov r5, r13`): followed too. r13 (the link), r14 (the stack) and the flags aren't counted. With no listing given, the newest build/*/loader.lst.

  fwregs.py --check [loader.lst]   compare with doc/firmware.md's entries (their "Registers:" lines):
                                   an error if a call changes a register its entry doesn't give'''
import sys, re, glob, os

HERE = os.path.dirname(os.path.abspath(__file__))
args = [a for a in sys.argv[1:] if a != '--check']
lst = args[0] if args else max(glob.glob(os.path.join(HERE, 'build', '*', 'loader.lst')), key=os.path.getmtime)

mem, labels, jbd, in_jbd = {}, {}, [], False
for line in open(lst):
    m = re.match(r'([0-9a-f]{8})\s+([0-9a-f]{8})\s', line)
    lab = re.match(r'([0-9a-f]{8})\s+([A-Za-z_]\w*):', line)
    ilab = re.match(r'([0-9a-f]{8})\s+[0-9a-f]{8}\s+([A-Za-z_]\w*):', line)   # a label beside its instruction
    if ilab: labels[ilab.group(2)] = int(ilab.group(1), 16)
    if lab:
        labels[lab.group(2)] = int(lab.group(1), 16)
        in_jbd = lab.group(2) == 'jb_defaults'
        continue
    if m:
        a, w = int(m.group(1), 16), int(m.group(2), 16)
        mem[a] = w
        if in_jbd:
            if 'WORD' in line: jbd.append(w)
            else: in_jbd = False

SLOTS = {}   # slot address -> name, from the slot table in the listing
for line in open(lst):
    m = re.match(r'(0000[0-9a-f]{4})\s+1f[0-9a-f]{6}\s+lld\s+pc, JV \+ (\d+)\s+# (.*)', line)
    if m: SLOTS[int(m.group(1), 16)] = (int(m.group(2)), m.group(3).strip())

# calls through a register whose targets are known: the label the call follows, and the routines it may
# reach (GRA LINE's point routine, in r6: plot_core for a line, tri_rec for a triangle's edges)
INDIRECT = {'gl_l': ['plot_core', 'tri_rec']}

NOWRITE = {0x06, 0x16, 0x18, 0x1A, 0x1E, 0x10, 0x11, 0x12}   # cmp scmp out sto lsto halt rti putpsr
GEN = list(range(1, 13))           # the registers counted: r1-r12
ALL7 = set(range(1, 8))

def sx(v, b): return v - (1 << b) if v & (1 << (b - 1)) else v

def target_of_slot(t):
    '''a slot's routine at reset, or t itself'''
    if t in SLOTS: return jbd[SLOTS[t][0]]
    return t

ind = {}      # an indirect call's address -> its targets
for lab, ts in INDIRECT.items():
    a = labels[lab]
    while not ((mem[a] >> 24) & 31 == 0x0C and (mem[a] >> 16) & 15 not in (0, 15)): a += 1
    ind[a] = [labels[x] for x in ts]

memo, busy = {}, set()
def summary(entry, link=13):
    '''the registers (r1-r12) a routine at entry, called with link register link, changes before it returns;
    None if it can't be followed'''
    entry = target_of_slot(entry)
    if (entry, link) in memo: return memo[(entry, link)]
    if (entry, link) in busy: return None
    busy.add((entry, link))
    changed, unknown, seen = set(), False, set()
    # A path's state: the registers r1-r12 that no longer hold the caller's value; the registers holding a
    # copy of the link (mov r5, r13), which a return may go through; r14's offset from its value at entry
    # (None once it can't be told); and the stack words holding a caller's value: (offset, register)
    def call(xs, ts, d):
        '''the changed registers after a call of one of the routines ts with link d; None if one can't be followed'''
        for t in ts:
            r = summary(t, d)
            if r is None: return None
            xs = xs | r
        return xs
    stack = [(entry, frozenset(), frozenset(), 0, frozenset())]
    while stack:
        state = stack.pop()
        if state in seen: continue
        seen.add(state)
        pc, xs, al, sp, sv = state
        if pc not in mem: unknown = True; continue
        w = mem[pc]
        pred, op, d, s = w >> 29, (w >> 24) & 31, (w >> 20) & 15, (w >> 16) & 15
        i16, i20 = sx(w & 0xFFFF, 16), w & 0xFFFFF
        if pred == 1:                                     # never runs
            stack.append((pc + 1, xs, al, sp, sv)); continue
        if pred != 0: stack.append((pc + 1, xs, al, sp, sv))   # a predicate that fails
        writes = op not in NOWRITE
        al2 = al - {d} if writes else al
        xs2 = xs | {d} if writes and 1 <= d <= 12 else xs
        if op in (0x0C, 0x1C):                            # jsr, ljsr: a call
            t = i20 if op == 0x1C else (i16 if s == 0 else (pc + 1 + i16 if s == 15 else None))
            ts = ind.get(pc, []) if t is None else [t & 0xFFFFF]
            r = call(xs, ts, d) if ts else None
            if r is None: unknown = True
            else: stack.append((pc + 1, r | ({d} if 1 <= d <= 12 else set()), al2, sp, sv))
        elif d == 15 and writes:                          # a jump
            if op == 0x00 and i16 == 0 and (s == link or s in al):   # the return
                changed.update(xs)
            elif op == 0x1F and pc in SLOTS or op == 0x1D or op == 0x00 and s in (0, 15):
                t = pc if op == 0x1F else (i20 if op == 0x1D else (i16 if s == 0 else pc + 1 + i16)) & 0xFFFFF
                if t in SLOTS:                            # through a slot: a tail call, its routine returns for us
                    r = call(xs, [t], 13)
                    if r is None: unknown = True
                    else: changed.update(r)
                else:
                    stack.append((t, xs, al, sp, sv))
            else:
                unknown = True                            # through a register or a table
        elif op == 0x1A and s == 14 and sp is not None:   # sto rX, r14, k
            a = sp + i16
            sv2 = frozenset(x for x in sv if x[0] != a)
            if 1 <= d <= 12 and d not in xs: sv2 = sv2 | {(a, d)}
            stack.append((pc + 1, xs, al, sp, sv2))
        elif op == 0x1B and s == 14 and 1 <= d <= 12:     # ld rX, r14, k: its own value back, or not
            back = sp is not None and (sp + i16, d) in sv
            stack.append((pc + 1, xs - {d} if back else xs | {d}, al2, sp, sv))
        elif d == 14 and writes:                          # r14 moves: pushes and pops
            if op == 0x00 and s == 14 and sp is not None:
                sp2 = sp + i16
                stack.append((pc + 1, xs, al, sp2, frozenset(x for x in sv if x[0] > sp2)))
            else:
                stack.append((pc + 1, xs, al, None, frozenset()))
        elif op == 0x10:                                  # halt
            pass
        else:
            if writes and op == 0x00 and i16 == 0 and (s == link or s in al): al2 = al2 | {d}   # a copy of the link
            stack.append((pc + 1, xs2, al2, sp, sv))
    busy.discard((entry, link))
    res = None if unknown else changed
    memo[(entry, link)] = res
    return res

def regs(rs):
    if rs is None: return 'r1-r7 (not followed)'
    if not rs: return 'none'
    rs = sorted(rs); out = []; i = 0
    while i < len(rs):
        j = i
        while j + 1 < len(rs) and rs[j + 1] == rs[j] + 1: j += 1
        out.append('r%d' % rs[i] if i == j else 'r%d-r%d' % (rs[i], rs[j])); i = j + 1
    return ', '.join(out)

def documented():
    '''doc/firmware.md's registers for each slot: its entries' "Registers:" lines'''
    doc, out, slots = open(os.path.join(HERE, '..', 'doc', 'firmware.md')).read(), {}, []
    for line in doc.split('\n'):
        if line.startswith('#### '):
            slots = [int(x, 16) for x in re.findall(r'\(0x(0[89A-F][0-9A-F]{2})\)', line)]
        m = re.match(r'- \*\*Registers:\*\* (?:changes (.*) and the flags; keeps the rest|only the flags change; every register is kept)\.', line)
        if m and slots:
            rs = set()
            for part in (m.group(1) or '').split(', '):
                if part:
                    a, _, b = part.partition('-')
                    rs.update(range(int(a[1:]), int((b or a)[1:]) + 1))
            for s in slots: out[s] = rs
            slots = []
    return out

if __name__ == '__main__':
    if '--check' in sys.argv:
        doc, bad = documented(), 0
        for slot in sorted(SLOTS):
            name, got = SLOTS[slot][1], summary(slot)
            if slot not in doc:
                print('fwregs.py: %s (0x%04X) has no Registers line in firmware.md' % (name, slot)); bad += 1
            elif got is None or not got <= doc[slot]:
                print('fwregs.py: %s (0x%04X) changes %s; firmware.md gives %s' % (name, slot, regs(got), regs(doc[slot]))); bad += 1
            elif got != doc[slot]:
                print('fwregs.py: %s (0x%04X): firmware.md gives %s, more than it changes (%s)' % (name, slot, regs(doc[slot]), regs(got)))
        print('fwregs.py: %d calls, %s' % (len(SLOTS), 'all as firmware.md gives' if not bad else '%d wrong in firmware.md' % bad))
        sys.exit(1 if bad else 0)
    for slot in sorted(SLOTS):
        k, name = SLOTS[slot]
        print('0x%04X  %-18s %s' % (slot, name, regs(summary(slot))))
