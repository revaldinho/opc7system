'''reorder.py in.s out.s list.order - put a program's busiest routines first, in the list's order (21/12/2026).

A BCPL program's routines land in memory in their source's order, so which of them share the instruction
cache's sets is luck. For a big program with a small busy part (BASIC), a loop's routines can evict each
other all the time though they would fit the cache. This moves whole routines in the linked assembler
(sial2opc.py's output, from either compiler), so the source keeps its readable order: sysrun.sh runs it
for a program with a <prog>.order beside its source.

The list: routine names, separated by spaces or line ends; # starts a comment. The routines named go
first in their module, in that order, the others after them in the source's order. The module's last
routine stays last (bcplcgopc7.b's data follows it). The SIAL route puts a module's statics after whichever
routine comes before their declaration: they are moved to before the last routine, so that the order
doesn't move them, as BASIC places its stack and memory by them (its start()). Nothing is added or taken
away, so the program's size doesn't change. A name that isn't a routine of the module is an error: the
list must follow the source. The names must all be from one module.

After the word rest: come the module's other routines (order/search.py writes them, 30/12/2026): they keep the
source's order. A routine in neither part is new since the list was made, and may be busy and badly placed
(an ON TIME check left out of it cost BASIC 4%): the build warns, and goes on. So does a name in rest: that
is no longer a routine. Put a busy one in the list (order/search.py search), a seldom-run one under rest:.
'''
import re, sys

def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    src, dst, order = sys.argv[1:]
    want = ' '.join(l.split('#')[0] for l in open(order)).split()
    rest = None
    if 'rest:' in want:
        k = want.index('rest:')
        want, rest = want[:k], want[k + 1:]
    if len(set(want)) != len(want):
        sys.exit('reorder.py: %s: named twice: %s' % (order, ' '.join(sorted({n for n in want if want.count(n) > 1}))))
    lines = open(src).read().split('\n')
    # each routine starts at a comment, "# Module Entry - name" (sial2opc.py) or "## Entry: name" (bcplcgopc7.b),
    # then its label, MODULE_name (or __start, for start)
    entry = re.compile(r'\s*(?:# Module Entry - |## Entry: )(\w+)')
    at = []                                                # (line, name, module)
    for i, l in enumerate(lines):
        m = entry.match(l)
        if m:
            label = next((x[1] for t in lines[i + 1:i + 4] if (x := re.match(r'(\w+):', t))), '')
            if label == '__start':                         # in the module it is found in
                mod = at[-1][2] if at else None
            else:
                mod = label[:-len(m[1]) - 1] if label.endswith('_' + m[1]) else None
            at.append((i, m[1], mod))
    mods = {mod for _, n, mod in at if n == (want or [''])[0] and mod}
    if len(mods) != 1:
        sys.exit('reorder.py: %s: %s is in %d modules' % (order, (want or ['(nothing)'])[0], len(mods)))
    mod = mods.pop()
    ks = [k for k, a in enumerate(at) if a[2] == mod]
    if ks != list(range(ks[0], ks[-1] + 1)):
        sys.exit("reorder.py: %s's routines are not together in %s" % (mod, src))
    body = {at[k][1]: lines[at[k][0]:at[k + 1][0]] for k in ks[:-1]}
    if len(body) != len(ks) - 1:
        sys.exit('reorder.py: two routines of %s have the same name' % mod)
    bad = [n for n in want if n not in body]
    if bad:
        sys.exit('reorder.py: %s: not routines of %s, or its last one: %s' % (order, mod, ' '.join(bad)))
    # the statics: words each with its own label, at a routine's end (a table has one label for its words)
    static = re.compile(r'\w+:\s+WORD\b')
    statics = []
    for n, b in body.items():
        k = len(b)
        while static.match(b[k - 1]):
            k -= 1
        statics += b[k:]
        del b[k:]
    if rest is not None:
        new = [n for n in body if n not in want and n not in rest]
        gone = [n for n in rest if n not in body and n != at[ks[-1]][1]]
        if new:
            print('reorder.py: warning: %s: routines in neither its list nor its rest: %s (new since the list was'
                  ' made? a busy one belongs in the list: order/search.py)' % (order, ' '.join(new)), file=sys.stderr)
        if gone:
            print('reorder.py: warning: %s: under rest: but not routines of %s: %s' % (order, mod, ' '.join(gone)),
                  file=sys.stderr)
    first = set(want)
    out = lines[:at[ks[0]][0]]
    for n in want + [n for n in body if n not in first]:
        out += body[n]
    out += statics + lines[at[ks[-1]][0]:]
    assert sorted(out) == sorted(lines)
    open(dst, 'w').write('\n'.join(out))

main()
