// fat.b - the SD card's FAT filesystem, read-only (04/12/2026; ../doc/storage.md step 3). Through the
// ROM's SD pack (SD INIT, SD READ BLOCK). FAT16 and FAT32, on a card with a partition table (the first
// FAT partition) or without one (a filesystem from block 0). Paths are "dir/sub/name" (a leading / is
// allowed; \ works as /), each part matched against the long name or the 8.3 name, either case.
//
//   fatmount()          start the card and read its filesystem: TRUE, or FALSE (fatresult2 says why).
//                       The other calls mount it the first time; fatmount again after changing cards.
//   fatopen(path)       a handle for the file or directory, or 0
//   fatrdch(h)          its next byte, or endstreamch at its end
//   fatread(h, v, n)    up to n bytes into v%0 onwards: how many (0 at the end)
//   fatsize(h)          a file's size in bytes (a directory's: maxint)
//   fatclose(h)
//   fatdir(path, fn)    fn(name, attr, size) for each entry of the directory (not . and ..; nor the
//                       volume label): how many, or -1 if there is no such directory. attr: #x10 a
//                       directory, #x01 read-only, #x02 hidden, #x04 system, #x20 archive
//   fatinfo()           12, 16 or 32 when mounted (FAT12 is refused), else 0
//   fatresult2          why the last call failed: fe_nocard, fe_nofs, fe_notfound, fe_read
SECTION "FAT"
GET "libhdr"
GET "opc7sys"

MANIFEST {
  // a handle: where it is in its cluster chain, and a buffer of one block
  h_first = 0       // first cluster (0: FAT16's root directory, or an empty file)
  h_clus            // the cluster now followed (0: past the end), and its number in the chain
  h_cidx
  h_size            // bytes (directories: maxint)
  h_pos             // the next byte's place
  h_bk              // the file's block in h_buf (-1: none)
  h_root16          // FAT16's root directory: blocks rootstart onwards, not clusters
  h_isdir
  h_buf             // 128 words
  h_upb = h_buf + 127
}

STATIC {
  mounted = 0       // the FAT type, 16 or 32, once mounted
  spc = 0; spcshift = 0                   // blocks a cluster, and its log 2
  fatstart = 0; datastart = 0             // the first FAT's block, cluster 2's block
  rootstart = 0; rootblocks = 0           // FAT16's root directory
  rootclus = 0                            // FAT32's
  nclus = 0                               // clusters (2 to nclus + 1)
  fatbuf = 0; fatblk = -1                 // a block of the FAT, cached
  freeh = 0                               // closed handles, for the next opens (the syslib's freevec
}                                         // gives nothing back: a CLI opens files for ever)

LET rdblock(b, v) = callrom(SD_READ_BLOCK, b, v) = 1

AND get16(v, i) = v%i | v%(i+1) << 8
AND get32(v, i) = v%i | v%(i+1) << 8 | v%(i+2) << 16 | v%(i+3) << 24

AND fail(why) = VALOF { fatresult2 := why; RESULTIS 0 }

// a FAT boot sector: the signature, a jump, 512 bytes a block, a power of 2 blocks a cluster, 1 or 2 FATs
AND isbpb(v) = VALOF
{ LET s = v%13
  UNLESS v%510 = #x55 & v%511 = #xAA RESULTIS FALSE
  UNLESS v%0 = #xEB | v%0 = #xE9 RESULTIS FALSE
  UNLESS get16(v, 11) = 512 & s > 0 & (s & (s - 1)) = 0 RESULTIS FALSE
  RESULTIS (v%16 = 1 | v%16 = 2) & get16(v, 14) > 0
}

AND fatmount() = VALOF
{ LET v = VEC 127
  LET vol, rsv, nf, tot, fsz = 0, 0, 0, 0, 0
  mounted, fatblk := 0, -1
  IF sys(Sys_ext, SD_INIT) = 0 RESULTIS fail(fe_nocard)
  UNLESS rdblock(0, v) RESULTIS fail(fe_read)
  UNLESS isbpb(v) DO                      // a partition table: its first FAT partition
  { vol := -1
    UNLESS v%510 = #x55 & v%511 = #xAA RESULTIS fail(fe_nofs)
    FOR e = 0 TO 3 DO
    { LET p = 446 + 16 * e
      LET t = v%(p + 4)
      IF vol < 0 & (t = #x01 | t = #x04 | t = #x06 | t = #x0B | t = #x0C | t = #x0E) DO vol := get32(v, p + 8)
    }
    IF vol < 0 RESULTIS fail(fe_nofs)
    UNLESS rdblock(vol, v) RESULTIS fail(fe_read)
    UNLESS isbpb(v) RESULTIS fail(fe_nofs)
  }
  spc, spcshift := v%13, 0
  WHILE (1 << spcshift) < spc DO spcshift := spcshift + 1   // (relations bind tighter than shifts)
  rsv, nf := get16(v, 14), v%16
  tot := get16(v, 19)
  IF tot = 0 DO tot := get32(v, 32)
  fsz := get16(v, 22)
  IF fsz = 0 DO fsz := get32(v, 36)
  fatstart := vol + rsv
  rootstart := fatstart + nf * fsz
  rootblocks := (get16(v, 17) * 32 + 511) >> 9
  datastart := rootstart + rootblocks
  nclus := (tot - (datastart - vol)) >> spcshift
  IF nclus < 4085 RESULTIS fail(fe_nofs)  // FAT12
  rootclus := 0
  IF nclus >= 65525 DO rootclus := get32(v, 44)
  UNLESS fatbuf DO fatbuf := getvec(127)
  mounted := nclus < 65525 -> 16, 32
  RESULTIS TRUE
}

AND fatinfo() = mounted

// the cluster after c in its chain, or 0 at the end (or for a bad link)
AND nextclus(c) = VALOF
{ LET b, i = 0, 0
  TEST mounted = 16
  THEN b, i := fatstart + (c >> 8), (c & 255) << 1
  ELSE b, i := fatstart + (c >> 7), (c & 127) << 2
  UNLESS b = fatblk DO
  { fatblk := -1
    UNLESS rdblock(b, fatbuf) DO { fatresult2 := fe_read; RESULTIS 0 }
    fatblk := b
  }
  TEST mounted = 16 THEN c := get16(fatbuf, i) ELSE c := get32(fatbuf, i) & #x0FFFFFFF
  IF c < 2 | c >= nclus + 2 RESULTIS 0
  RESULTIS c
}

// block k of h's file into its buffer: TRUE, or FALSE past the end of its chain (or a read failing)
AND hblock(h, k) = VALOF
{ LET b = 0
  IF h!h_bk = k RESULTIS TRUE
  TEST h!h_root16
  THEN { IF k >= rootblocks RESULTIS FALSE
         b := rootstart + k
       }
  ELSE { LET ci = k >> spcshift
         IF ci < h!h_cidx DO h!h_clus, h!h_cidx := h!h_first, 0      // back: from the start
         WHILE h!h_cidx < ci & h!h_clus DO h!h_clus, h!h_cidx := nextclus(h!h_clus), h!h_cidx + 1
         IF h!h_clus = 0 RESULTIS FALSE
         b := datastart + ((h!h_clus - 2) << spcshift) + (k & (spc - 1))
       }
  h!h_bk := -1
  UNLESS rdblock(b, h + h_buf) DO { fatresult2 := fe_read; RESULTIS FALSE }
  h!h_bk := k
  RESULTIS TRUE
}

AND newh(first, size, isdir) = VALOF
{ LET h = freeh
  TEST h THEN freeh := h!0 ELSE h := getvec(h_upb)
  IF isdir & first = 0 & mounted = 32 DO first := rootclus      // ".." of a top directory
  h!h_first, h!h_clus, h!h_cidx := first, first, 0
  h!h_size := isdir -> maxint, size
  h!h_pos, h!h_bk := 0, -1
  h!h_root16 := isdir & first = 0
  h!h_isdir := isdir
  RESULTIS h
}

AND fatrdch(h) = VALOF
{ LET p = h!h_pos
  IF p >= h!h_size RESULTIS endstreamch
  UNLESS hblock(h, p >> 9) RESULTIS endstreamch
  h!h_pos := p + 1
  RESULTIS (h + h_buf)%(p & 511)
}

AND fatread(h, v, n) = VALOF
{ LET got = 0
  WHILE got < n DO
  { LET p = h!h_pos
    LET k = 512 - (p & 511)
    LET buf, o = h + h_buf, p & 511
    IF k > n - got DO k := n - got
    IF k > h!h_size - p DO k := h!h_size - p
    IF k <= 0 BREAK
    UNLESS hblock(h, p >> 9) BREAK
    FOR i = 0 TO k - 1 DO v%(got + i) := buf%(o + i)
    h!h_pos, got := p + k, got + k
  }
  RESULTIS got
}

AND fatsize(h) = h!h_size
AND fatclose(h) BE IF h DO { h!0 := freeh; freeh := h }

// the 8.3 name of the entry at v%o, as a string in s ("NAME.EXT", lower case where the entry says so)
AND name83(v, o, s) BE
{ LET n, lc = 0, v%(o + 12)
  FOR i = 0 TO 7 DO
  { LET c = v%(o + i)
    IF c = ' ' BREAK
    IF i = 0 & c = #x05 DO c := #xE5
    IF (lc & 8) ~= 0 & 'A' <= c <= 'Z' DO c := c + 32
    n := n + 1; s%n := c
  }
  UNLESS v%(o + 8) = ' ' DO
  { n := n + 1; s%n := '.'
    FOR i = 8 TO 10 DO
    { LET c = v%(o + i)
      IF c = ' ' BREAK
      IF (lc & 16) ~= 0 & 'A' <= c <= 'Z' DO c := c + 32
      n := n + 1; s%n := c
    }
  }
  s%0 := n
}

AND sum83(v, o) = VALOF
{ LET s = 0
  FOR i = 0 TO 10 DO s := (((s & 1) << 7) + (s >> 1) + v%(o + i)) & 255
  RESULTIS s
}

// each entry of directory h: fn(v, o, name, short, arg) with the entry at v%o, its name (the long one if
// it has one) and its 8.3 name, until fn gives TRUE (then the result is TRUE) or the directory ends
AND scandir(h, fn, arg) = VALOF
{ LET long = VEC 64                       // up to 255 characters
  AND short = VEC 3
  LET lsum, e = -1, 0
  { LET p = e << 5
    LET v, o, c = h + h_buf, p & 511, 0
    UNLESS hblock(h, p >> 9) RESULTIS FALSE
    c := v%o
    IF c = 0 RESULTIS FALSE               // the end
    TEST c = #xE5 THEN lsum := -1         // deleted
    ELSE TEST (v%(o + 11) & #x3F) = #x0F
    THEN { LET seq = c & #x1F             // a piece of a long name: 13 characters
           IF (c & #x40) ~= 0 DO long%0 := seq * 13 > 255 -> 255, seq * 13
           IF seq = 0 DO seq := 1
           lsum := v%(o + 13)
           FOR k = 0 TO 12 DO
           { LET j = (seq - 1) * 13 + k + 1
             LET ch = get16(v, o + (k < 5 -> 1 + 2 * k, k < 11 -> 4 + 2 * k, 6 + 2 * k))
             IF j > 255 BREAK
             IF ch = 0 & j <= long%0 DO long%0 := j - 1
             UNLESS ch = 0 | ch = #xFFFF DO long%j := ch < 127 -> ch, '?'
           }
         }
    ELSE { name83(v, o, short)
           UNLESS (v%(o + 11) & 8) ~= 0 DO          // not the volume label
             IF fn(v, o, (lsum = sum83(v, o) & long%0 > 0 -> long, short), short, arg) RESULTIS TRUE
           lsum := -1
         }
    e := e + 1
  } REPEAT
}

AND same(a, b) = VALOF
{ UNLESS a%0 = b%0 RESULTIS FALSE
  FOR i = 1 TO a%0 UNLESS capitalch(a%i) = capitalch(b%i) RESULTIS FALSE
  RESULTIS TRUE
}

// for fatopen's search: arg!0 the name wanted; when found, the entry's cluster, size and attributes in
// arg!1-3
AND match(v, o, name, short, arg) = VALOF
{ UNLESS same(name, arg!0) | same(short, arg!0) RESULTIS FALSE
  arg!1 := get16(v, o + 26) | get16(v, o + 20) << 16
  arg!2 := get32(v, o + 28)
  arg!3 := v%(o + 11)
  RESULTIS TRUE
}

AND mountfirst() = mounted -> TRUE, fatmount()

AND fatopen(path) = VALOF
{ LET part = VEC 64
  LET arg = VEC 3
  LET h, i = 0, 1
  UNLESS mountfirst() RESULTIS 0
  h := newh((mounted = 32 -> rootclus, 0), 0, TRUE)    // the root (a conditional argument needs brackets)
  { LET n = 0
    WHILE i <= path%0 & (path%i = '/' | path%i = '\') DO i := i + 1
    IF i > path%0 RESULTIS h
    UNLESS h!h_isdir DO { fatclose(h); RESULTIS fail(fe_notfound) }
    WHILE i <= path%0 & path%i ~= '/' & path%i ~= '\' DO
    { IF n < 255 DO { n := n + 1; part%n := path%i }
      i := i + 1
    }
    part%0 := n
    arg!0 := part
    UNLESS scandir(h, match, arg) DO
    { fatclose(h)
      RESULTIS fail(fatresult2 = fe_read -> fe_read, fe_notfound)
    }
    fatclose(h)
    h := newh(arg!1, arg!2, (arg!3 & #x10) ~= 0)
  } REPEAT
}

// fatdir's: each entry to the caller's fn, but . and ..
AND listone(v, o, name, short, arg) = VALOF
{ UNLESS v%o = '.' DO
  { (arg!0)(name, v%(o + 11), get32(v, o + 28))
    arg!1 := arg!1 + 1
  }
  RESULTIS FALSE
}

AND fatdir(path, fn) = VALOF
{ LET arg = VEC 1
  LET h = fatopen(path)
  UNLESS h RESULTIS -1
  UNLESS h!h_isdir DO { fatclose(h); fatresult2 := fe_notfound; RESULTIS -1 }
  arg!0, arg!1 := fn, 0
  fatresult2 := 0
  scandir(h, listone, arg)
  fatclose(h)
  RESULTIS arg!1
}
