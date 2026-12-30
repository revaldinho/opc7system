#!/usr/bin/env python3
'''search.py - find an order for BASIC's routines that suits the caches (21/12/2026): software/basic.order

  order/search.py trace               build BASIC and trace the programs here in simulation (first; after a change to BASIC)
  order/search.py score [list...]     what the model gives for the source's order, software/basic.order and these lists
  order/search.py search [-o list]    look for a better list, written to list (default build/order/new.order)
  order/search.py time list           time BASIC with this list against software/basic.order, in the real simulation

Options: -j N, processes at once (default 8); -t S, seconds a search takes (default 120); -n N, routines
listed (default 45). Then copy the list (with its rest:) into software/basic.order, under its comment, and before keeping
it run BASIC's tests and ClockSP5 on the boards.

Why: BASIC's busy routines fit the instruction cache, but which of them share its sets depends on where they are, and
in the Tang Nano's (4K words, 2-way) three lines that share a set push each other out (doc/basic.md). reorder.py puts
the routines of a list first in memory.

trace runs each program of programs/ and check/ with BASIC built by both compilers, in the source's order, and keeps
every address fetched (wrongly predicted jumps' too: they fill lines) and read. The model (model.c) then counts the
fills with the routines moved anywhere; trace checks it against the simulation's own count. The caches are the Tang
Nano's and the ULX3S's (8K words each). A program's figure is the percentage of its cycles spent on fills, those of
BASIC's start and of typing the program taken away. The score, lower is better, adds for each compiler the mean of
the Tang Nano's figures, 0.15 of the worst, half the ULX3S's mean and 0.1 of its worst: the worst count because an
order found for the mean alone made one loop a third slower. The search is simulated annealing, a process for each
start; the first starts from software/basic.order, so the result is never worse. It uses programs/ only: check/ is to see that an order suits programs it wasn't made for. A kind of loop that
isn't in programs/ may come out slower, so add one (short: 1 to 5 million cycles) if BASIC gains a new kind.
'''
import concurrent.futures, ctypes, glob, math, os, random, re, subprocess, sys, textwrap, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SYS = os.path.dirname(HERE)
WORK = SYS + '/build/order'
ORDER = os.path.dirname(SYS) + '/software/basic.order'
PROGS, CHECK = ([os.path.basename(f)[:-4] for f in sorted(glob.glob('%s/%s/*.bas' % (HERE, d)))] for d in ('programs', 'check'))
COMPILERS = ('sial', 'cg')
BOARDS = {'tang': dict(SDRAM='1', RATIO='2', MHZ='81', CAP_T='5'),
          'ulx3s': dict(SDRAM='1', SDW='16', CAP_NEG='1', MHZ='50', WB='8', ICAW='13', DCAW='13')}
CACHES = {'tang': (8, 9), 'ulx3s': (9, 10)}        # set bits: the instruction cache (2-way), the data cache (1-way)
IFILL, DFILL = 32, 30                              # a fill's cycles, about
AT = 0x20000                                       # where the CLI loads BASIC


def fail(s):
    sys.exit('search.py: ' + s)


# ---- simulation

def build(comp, board, order, to):
    '''BASIC built with a list and the board's simulator, by sysrun.sh (its run only starts BASIC); the files to WORK/to'''
    env = dict(os.environ, **BOARDS[board], CODESTART=hex(AT), STDIN=WORK + '/none.txt', ORDER=order)
    for v in ('CG', 'LOAD', 'BOOT', 'IMAGE', 'VIDEO', 'MDC', 'SIM', 'SIMARGS', 'UNCACHED'):
        env.pop(v, None)
    if comp == 'cg':
        env['CG'] = '1'
    r = subprocess.run(['./sysrun.sh', 'basic'], cwd=SYS, env=env, capture_output=True, text=True)
    b = BOARDS[board]                              # sysrun.sh's name for its directory
    w = SYS + '/build/basic' + ('.cg' if comp == 'cg' else '') + '.sdram' + (
        '.w16.wb8.50m.ia13.da13' if board == 'ulx3s' else '.r2.81m') + '.at' + hex(AT)
    if not re.search(r'halted at cycle', r.stdout + open(w + '/sim.log').read()) or 'reorder.py' in r.stderr:
        fail('BASIC (%s, %s) not built: %s' % (comp, board, (r.stdout + r.stderr)[-500:]))
    os.makedirs(to, exist_ok=True)
    for f in ('rom.hex', 'iorom.hex', 'ram.hex', 'basic.lst'):
        subprocess.run(['cp', w + '/' + f, to + '/' + f], check=True)
    for f in ('sd.hex', 'Vsys'):
        subprocess.run(['ln', '-sfn', os.path.realpath(w + '/' + f), to + '/' + f], check=True)


def simulate(image, prog, trace=False):
    '''run a program; its cycles, instruction and data fills, and output'''
    d = '%s/run/%s.%s' % (WORK, os.path.basename(image), prog)
    subprocess.run(['rm', '-rf', d], check=True)
    os.makedirs(d)
    for f in ('rom.hex', 'iorom.hex', 'ram.hex', 'sd.hex'):
        os.symlink(image + '/' + f, d + '/' + f)
    text = ''
    if prog != 'none':
        src = [p for p in ('%s/%s/%s.bas' % (HERE, k, prog) for k in ('programs', 'check')) if os.path.exists(p)][0]
        text = open(src).read() + 'RUN\n'
    open(d + '/uart.in', 'w').write('g %x\r%sQUIT\n' % (AT, text))
    # (the SDRAM model's lines about data not driven are Verilator's, and many)
    subprocess.run("set -o pipefail; timeout 600 %s/Vsys +verilator+quiet +memstats +maxcycles=100000000 %s | grep -v 'WRITE data not' > sim.log"
                   % (image, '+fetches' if trace else ''), shell=True, executable='/bin/bash', cwd=d)
    log = open(d + '/sim.log').read()
    m = re.search(r'memstats: cycles (\d+);.*?I fills (\d+), D fills (\d+)', log)
    if not m or 'halted at cycle' not in log:
        fail('%s did not end: %s' % (prog, d))
    return [int(x) for x in m.groups()] + [open(d + '/uart.out', errors='replace').read()]


def parallel(jobs, f, args):
    with concurrent.futures.ThreadPoolExecutor(jobs) as p:
        return list(p.map(lambda a: f(*a), args))


def trace(jobs):
    os.makedirs(WORK + '/trace', exist_ok=True)
    open(WORK + '/none.txt', 'w').write('QUIT\n')
    parallel(2, build, [(c, 'tang', HERE + '/source.order', WORK + '/base.' + c) for c in COMPILERS])
    lib = library()

    def one(c, p):
        r = simulate('%s/base.%s' % (WORK, c), p, True)
        d = '%s/run/base.%s.%s/' % (WORK, c, p)
        for kind in ('fetches', 'reads'):
            if lib.pack((d + kind + '.txt').encode(), ('%s/trace/%s.%s.%s' % (WORK, c, p, kind)).encode()) < 0:
                fail('cannot write the trace of ' + p)
            os.remove(d + kind + '.txt')           # (tens of megabytes each)
        return c, p, r
    res = parallel(jobs, one, [(c, p) for p in ['none'] + PROGS + CHECK for c in COMPILERS])
    with open(WORK + '/trace/runs.txt', 'w') as f:
        for c, p, r in res:
            print(c, p, *r[:3], file=f)
    m = Model()                                    # the model against the simulation: BASIC's start taken away
    bad = 0
    for c in COMPILERS:
        for p in PROGS + CHECK:
            i, d = m.raw(c, p, m.identity, 'tang')
            want = [m.runs[c, p][k] - m.runs[c, 'none'][k] for k in (1, 2)]
            if [i, d] != want:
                bad += 1
                print('%s %s: the model has %d and %d fills, the simulation %d and %d' % (c, p, i, d, *want))
    print('%d programs traced with each compiler; the model %s' % (len(PROGS + CHECK),
          'gives the simulation\'s fills' if not bad else 'is WRONG for %d runs' % bad))
    return bad


# ---- the model

def library():
    so = WORK + '/model.so'
    if not os.path.exists(so) or os.path.getmtime(so) < os.path.getmtime(HERE + '/model.c'):
        os.makedirs(WORK, exist_ok=True)
        subprocess.run(['gcc', '-O3', '-shared', '-fPIC', '-o', so, HERE + '/model.c'], check=True)
    lib = ctypes.CDLL(so)
    lib.pack.restype = lib.fills.restype = ctypes.c_long
    return lib


class Model:
    def __init__(self):
        if not os.path.exists(WORK + '/trace/runs.txt'):
            fail('no traces: run "search.py trace" first')
        self.lib = library()
        self.identity = np.arange(1 << 20, dtype=np.int32)
        self.runs, self.tr, self.rout = {}, {}, {}
        for l in open(WORK + '/trace/runs.txt'):
            c, p, *n = l.split()
            self.runs[c, p] = [int(x) for x in n]
            for kind in ('fetches', 'reads'):
                self.tr[c, p, kind] = np.fromfile('%s/trace/%s.%s.%s' % (WORK, c, p, kind), dtype=np.uint32)
        if [p for p in PROGS + CHECK if ('cg', p) not in self.runs]:
            fail('a program has no trace: run "search.py trace" again')
        for c in COMPILERS:
            self.rout[c] = self.routines('%s/base.%s/basic.lst' % (WORK, c))
        self.names = list(self.rout['sial'])
        if set(self.names) != set(self.rout['cg']):
            fail('the compilers\' listings have different routines')
        self.busy = self.busiest()
        self.zero = {(c, b): self.count(c, 'none', self.identity, b) for c in COMPILERS for b in BOARDS}

    def routines(self, lst):
        '''BASIC's routines in a listing, but for the last: name: (address, words), in the source's order'''
        L = open(lst).read().split('\n')
        at = []
        for i, l in enumerate(L):
            m = re.match(r'([0-9a-f]{8})\s+(?:BASIC_([A-Za-z]\w*)|__(start)):', l)
            n = m and (m[2] or m[3])
            if n and not re.match(r'[LM]\d+$', n) and (not at or n != at[-1][0]):   # (L123, M123: labels)
                at.append((n, int(m[1], 16), i))
        i = at[-1][2] - 1                          # reorder.py's place for the statics: before the last routine
        end = at[-1][1]
        while i > 0:
            m = re.match(r'([0-9a-f]{8})\s+[0-9a-f]{8}\s+\w+:\s+WORD\b', L[i])
            if m:
                end = int(m[1], 16)
            elif not re.match(r'\s*(#.*)?$', L[i][8:]) and L[i].strip():
                break
            i -= 1
        ends = [a for _, a, _ in at[1:-1]] + [end]
        return {n: (a, e - a) for (n, a, _), e in zip(at[:-1], ends)}

    def raw(self, c, p, mp, board):                # a program's fills, BASIC's start taken away
        a, z = self.count(c, p, mp, board), self.count(c, 'none', mp, board)
        return a[0] - z[0], a[1] - z[1]

    def count(self, c, p, mp, board):
        r = []
        for kind, bits, ways in zip(('fetches', 'reads'), CACHES[board], (2, 1)):
            t = self.tr[c, p, kind]
            r.append(self.lib.fills(t.ctypes.data_as(ctypes.c_void_p), ctypes.c_long(len(t) // 2),
                                    mp.ctypes.data_as(ctypes.c_void_p), bits, ways))
        return r

    def busiest(self):
        '''the routines, most fetched from first (each program and compiler counting alike)'''
        heat = dict.fromkeys(self.names, 0.0)
        for c in COMPILERS:
            ident = np.zeros(1 << 20, dtype=np.int32)
            for k, n in enumerate(self.names):
                a, s = self.rout[c][n]
                ident[a:a + s] = k + 1
            visits = lambda p: np.bincount(ident[self.tr[c, p, 'fetches'][0::2]], minlength=len(self.names) + 1)[1:]
            z = visits('none')
            for p in PROGS:
                v = np.maximum(visits(p) - z, 0)
                for k, n in enumerate(self.names):
                    heat[n] += v[k] / max(1, v.sum())
        return sorted(self.names, key=lambda n: -heat[n])

    def place(self, c, first):
        '''where each address goes with these routines first'''
        mp = self.identity.copy()
        p = self.rout[c][self.names[0]][0]
        s = set(first)
        for n in first + [n for n in self.names if n not in s]:
            a, k = self.rout[c][n]
            mp[a:a + k] = np.arange(p, p + k)
            p += k
        return mp

    def score(self, first, progs=None):
        '''the score, and for each compiler and board the mean and the worst percentage'''
        progs = progs or PROGS
        total, parts = 0.0, []
        for c in COMPILERS:
            mp = self.place(c, first)
            for b, mean, worst in (('tang', 1, .15), ('ulx3s', .5, .1)):
                z = self.count(c, 'none', mp, b)
                q = []
                for p in progs:
                    i, d = self.count(c, p, mp, b)
                    q.append(100 * ((i - z[0]) * IFILL + (d - z[1]) * DFILL) / (self.runs[c, p][0] - self.runs[c, 'none'][0]))
                parts += [sum(q) / len(q), max(q)]
                total += mean * parts[-2] + worst * parts[-1]
        return total, parts


def read(f):
    '''a list's routines, those under rest: (the others, left in the source's order) not among them'''
    w = ' '.join(l.split('#')[0] for l in open(f)).split()
    return w[:w.index('rest:')] if 'rest:' in w else w


def show(m, name, first):
    bad = [n for n in first if n not in m.names]
    if bad:
        fail('%s: not routines of BASIC, or its last one: %s' % (name, ' '.join(bad)))
    f = lambda r: '%6.1f  ' % r[0] + ' '.join('%5.1f' % x for x in r[1])
    print('%-22s%s   | %s' % (name.split('/')[-1][-21:], f(m.score(first)), f(m.score(first, CHECK))), flush=True)


def heading():
    print('%-22s score  %s   | check/: the same' % ('', 'sial: tang, ulx3s    cg: tang, ulx3s   (mean worst, % of cycles)'))


def anneal(k, seed, seconds, count):
    '''the k'th search: the first from software/basic.order (with small changes only), the others from the busiest routines'''
    m = Model()
    r = random.Random(seed + k)
    cur = [n for n in read(ORDER) if n in m.names] if k == 0 else m.busy[:count]
    count, hot = len(cur), .2 if k == 0 else 2
    if k % 2:
        r.shuffle(cur)
    c = m.score(cur)[0]
    best = c, cur
    t0 = time.time()
    while (part := (time.time() - t0) / seconds) < 1:
        temp = hot * (.02 / hot) ** part
        o = cur[:]
        i, j = r.sample(range(count), 2)
        if r.random() < .5:
            o.insert(j, o.pop(i))
        else:
            o[i], o[j] = o[j], o[i]
        d = m.score(o)[0]
        if d < c or r.random() < math.exp((c - d) / temp):
            cur, c = o, d
            if c < best[0]:
                best = c, cur
    return best


def search(jobs, seconds, count, out):
    m = Model()
    heading()
    show(m, "the source's order", [])
    show(m, 'software/basic.order', read(ORDER))
    seed = random.randrange(1 << 30)
    with concurrent.futures.ProcessPoolExecutor(jobs) as p:
        res = sorted(p.map(anneal, range(jobs), [seed] * jobs, [seconds] * jobs, [count] * jobs))
    for c, o in res:
        show(m, 'found', o)
    rest = [n for n in m.names if n not in res[0][1]]         # (for reorder.py's warning of routines added since)
    open(out, 'w').write('# by order/search.py, score %.1f\n' % res[0][0] + textwrap.fill(' '.join(res[0][1]), 100) +
                         '\nrest:\n' + textwrap.fill(' '.join(rest), 100) + '\n')
    print('the best is in', out)


def timing(jobs, order):
    '''the real simulation, both boards and compilers: this list against software/basic.order'''
    open(WORK + '/none.txt', 'w').write('QUIT\n') if os.path.isdir(WORK) else fail('run "search.py trace" first')
    img = lambda c, b, k: '%s/%s.%s.%s' % (WORK, k, b, c)
    for k, o in (('old', ORDER), ('new', os.path.abspath(order))):      # (the four builds of one list have directories apart)
        read(o)
        parallel(4, build, [(c, b, o, img(c, b, k)) for c in COMPILERS for b in BOARDS])
    todo = [(c, b, k, p) for p in ['none'] + PROGS + CHECK for c in COMPILERS for b in BOARDS for k in ('old', 'new')]
    r = dict(zip(todo, parallel(jobs, lambda c, b, k, p: simulate(img(c, b, k), p), todo)))
    cols = [(c, b) for b in BOARDS for c in COMPILERS]
    print('speed, new against old: ' + ''.join('%12s' % (b + ' ' + c) for c, b in cols))
    all_ = {x: [] for x in cols}
    for p in PROGS + CHECK:
        s = []
        for c, b in cols:
            old, new = r[c, b, 'old', p], r[c, b, 'new', p]
            if old[3] != new[3]:
                fail('%s (%s, %s): the output differs' % (p, c, b))
            all_[c, b].append((old[0] - r[c, b, 'old', 'none'][0]) / (new[0] - r[c, b, 'new', 'none'][0]))
            s.append(all_[c, b][-1])
        print('%-24s' % (p + (' (check)' if p in CHECK else '')) + ''.join('%12.3f' % x for x in s))
    print('%-24s' % 'mean' + ''.join('%12.3f' % math.exp(sum(map(math.log, all_[x])) / len(all_[x])) for x in cols))


def main():
    a, opt = [], {'-j': '8', '-t': '120', '-n': '45', '-o': WORK + '/new.order'}
    it = iter(sys.argv[1:])
    for x in it:
        if x in opt:
            opt[x] = next(it, None) or fail(x + ' needs a value')
        else:
            a.append(x)
    jobs = int(opt['-j'])
    if a == ['trace']:
        sys.exit(1 if trace(jobs) else 0)
    elif a[:1] == ['score']:
        m = Model()
        heading()
        show(m, "the source's order", [])
        for f in [ORDER] + a[1:]:
            show(m, f, read(f))
    elif a == ['search']:
        search(jobs, float(opt['-t']), int(opt['-n']), opt['-o'])
    elif a[:1] == ['time'] and len(a) == 2:
        timing(jobs, a[1])
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main()
