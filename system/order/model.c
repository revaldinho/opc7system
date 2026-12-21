/* model.c - the caches of opc7_cache.v as search.py needs them (21/12/2026): how many line fills a trace of
   addresses makes with the program's routines moved. search.py compiles it as a library.
   A trace is runs of consecutive addresses, (start, length) pairs; map[a] is where address a is moved to. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
/* the testbench's text trace (an address in hex on each line) to a file of runs; the number of runs, or -1 */
long pack(const char *in, const char *out) {
  FILE *f = fopen(in, "r"), *g = fopen(out, "wb"); char b[64]; unsigned r[2] = {0, 0}; long n = 0;
  if (!f || !g) return -1;
  while (fgets(b, sizeof b, f)) {
    char *e; unsigned a = strtoul(b, &e, 16);
    if (e == b || a >= 0x100000 || (r[1] && a == r[0] + r[1] - 1)) continue;     /* (the same word again: no fill) */
    if (r[1] && a == r[0] + r[1]) { r[1]++; continue; }
    if (r[1]) { fwrite(r, 4, 2, g); n++; }
    r[0] = a; r[1] = 1;
  }
  if (r[1]) { fwrite(r, 4, 2, g); n++; }
  fclose(f);
  return fclose(g) ? -1 : n;
}
/* the fills: ways 1 or 2 (the one not used last is replaced), 2**setbits sets, lines of 8 words */
long fills(const unsigned *t, long runs, const int *map, int setbits, int ways) {
  unsigned mask = (1u << setbits) - 1, last = ~0u, *w = malloc(8u << setbits); long n = 0;
  memset(w, 0xff, 8u << setbits);
  for (long i = 0; i < runs; i++)
    for (unsigned a = t[2 * i], e = a + t[2 * i + 1]; a < e; a++) {
      unsigned l = (unsigned)map[a] >> 3, *q = w + 2 * (l & mask);
      if (l == last) continue;
      last = l;
      if (q[0] == l) continue;
      if (ways == 2) { if (q[1] != l) n++; q[1] = q[0]; } else n++;
      q[0] = l;
    }
  free(w);
  return n;
}
