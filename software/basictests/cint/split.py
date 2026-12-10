# split.py basic.b basicplat.h -> basicn.b, basicglobals.h: the native (Cintcode) build of OPC7 BASIC.
# Cintcode's relative addresses reach +-32K bytes, and BASIC's code is longer (calls, and each section's
# global initialisation table, which must reach every function), so natively it is two sections: every
# function (basic.b's and the cint basicplat.h's) a global, and the statics globals too, given their
# values by nstatics() at start's beginning. The OPC7 builds compile basic.b as it is.
import re, sys, os
# edit.h (the line editor) goes in just before the STATIC block, after basic.b's MANIFESTs (the second
# section repeats those), so its functions become globals too
src = open(sys.argv[1]).read().replace('GET "edit"\n', '')
edit = open(os.path.join(os.path.dirname(os.path.realpath(sys.argv[1])), 'edit.h')).read()
src = src.replace('\nSTATIC {', '\n' + edit + '\nSTATIC {', 1).split('\n')
plat = open(sys.argv[2]).read()
s0 = next(i for i, l in enumerate(src) if l.startswith('STATIC {'))
s1 = next(i for i in range(s0, len(src)) if src[i].startswith('}'))
m0 = next(i for i, l in enumerate(src) if l.startswith('MANIFEST {'))
m1 = next(i for i in range(m0, len(src)) if src[i].startswith('}'))
stat = []
for l in src[s0 + 1:s1]:
    l = l.split('//')[0]
    stat += re.findall(r'([a-z][a-z0-9_]*)\s*=\s*([^;]+?)\s*(?:;|$)', l)
fns = [n for n in re.findall(r'^(?:LET|AND) ([a-z][a-z0-9_]*)', '\n'.join(src), re.M) if n != 'start']
fns += re.findall(r'^(?:LET|AND) ([a-z][a-z0-9_]*)', plat, re.M)
names = fns + [n for n, _ in stat] + ['nstatics']
with open('basicglobals.h', 'w') as g:
    g.write('GLOBAL {\n' + ''.join('  %s: ug + %d\n' % (n, i) for i, n in enumerate(names)) + '}\n')
body = src[s1 + 1:]
init = 'LET nstatics() BE\n{ ' + '\n  '.join('%s := %s' % s for s in stat) + '\n}'
# the second section starts at the function nearest the middle of the code
fl = [i for i, l in enumerate(body) if l.startswith('AND ')]
cut = min(fl, key=lambda i: abs(i - len(body) // 2))
head2 = ['.', 'SECTION "BASIC2"', 'GET "libhdr"', 'GET "opc7sys"', 'GET "basicglobals"'] + src[m0:m1 + 1]
body[cut] = 'LET' + body[cut][3:]
out = src[:s0] + [init] + body[:cut] + head2 + body[cut:]
out = '\n'.join(out)
out = re.sub(r'(\n(?:LET|AND) start\(\) = VALOF[^\n]*\n\{[^\n]*\n)', r'\1  nstatics()\n', out, count=1)
open('basicn.b', 'w').write(out)
