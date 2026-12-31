// fat.b - the SD card's FAT filesystem (04/12/2026; ../doc/storage.md steps 3 and 6). Through the
// ROM's SD pack (SD INIT, SD READ BLOCK, SD WRITE BLOCK). FAT16 and FAT32, on a card with a partition table (the first
// FAT partition) or without one (a filesystem from block 0). Paths are "dir/sub/name" (a leading / is
// allowed; \ works as /), each part matched against the long name or the 8.3 name, either case.
//
//   fatmount()          start the card and read its filesystem: TRUE, or FALSE (fatresult2 says why).
//                       The other calls mount it the first time; fatmount again after changing cards.
//   fatopen(path)       a handle for the file or directory, or 0
//   fatrdch(h)          its next byte, or endstreamch at its end
//   fatread(h, v, n)    up to n bytes into v%0 onwards: how many (0 at the end)
//   fatsize(h)          a file's size in bytes (a directory's: maxint)
//   fatclose(h)         and for a file being written, its last block, the FAT and its entry: TRUE, or
//                       FALSE if a write failed
//   fatcreate(path)     a handle for writing a file from its start: an existing file is emptied (its long
//                       name kept); a new one gets an 8.3 entry if its name is 8.3 (in lower case it stays
//                       so), else a long name and an 8.3 alias (NAME~1.EXT); 0 if not
//   fatwrch(h, ch)      a byte to it: TRUE, or FALSE (the card full, or a write failed)
//   fatwrite(h, v, n)   n bytes from v%0 onwards: how many were written
//   fatdelete(path)     a file or an empty directory deleted: TRUE, or FALSE
//   fatmkdir(path)      a new directory (with its . and ..): TRUE, or FALSE (07/12/2026)
//   fatrename(from, to) an entry renamed, or moved to another directory (to's directories must exist; a
//                       directory not into itself): TRUE, or FALSE (07/12/2026)
//   fatupdate(path)     a handle for reading and writing an existing file (from its start; fatrdch,
//                       fatwrch and the rest on it), or 0 (07/12/2026, BASIC's OPENUP)
//   fatseek(h, pos)     the next byte read or written at pos (at most the file's size): TRUE, or FALSE
//   fatdir(path, fn)    fn(name, attr, size) for each entry of the directory (not . and ..; nor the
//                       volume label): how many, or -1 if there is no such directory. attr: #x10 a
//                       directory, #x01 read-only, #x02 hidden, #x04 system, #x20 archive
//   fatinfo()           12, 16 or 32 when mounted (FAT12 is refused), else 0
//   fatresult2          why the last call failed: fe_nocard, fe_nofs, fe_notfound, fe_read, fe_full,
//                       fe_badname (not a name a file can have), fe_denied (a directory, or read-only),
//                       fe_write, fe_nomem (getvec gave 0), fe_exists (to's name is taken), fe_notempty
//                       (deleting a directory that has entries)
// Writing: the FAT is changed through one cached block, written to every copy when another block is
// needed and at fatclose; clusters are taken from a hint onwards; FAT32's FSInfo free count is set to
// unknown (0xFFFFFFFF) at the first change, as the specification allows. Files are written in order
// from their start (or, with fatupdate, anywhere: blocks holding data are read first). Files written get the date and time from the calendar clock (rtcget, the ULX3S's, 30/12/2026), or, with none or
// it not set, the date fat_date.
SECTION "FAT"
GET "libhdr"
GET "opc7sys"

MANIFEST {
  fat_date = (2026 - 1980) << 9 | 12 << 5 | 4                 // 04/12/2026 (with no clock)
  // a handle: where it is in its cluster chain, and a buffer of one block
  h_first = 0       // first cluster (0: FAT16's root directory, or an empty file)
  h_clus            // the cluster now followed (0: past the end), and its number in the chain
  h_cidx
  h_size            // bytes (directories: maxint)
  h_pos             // the next byte's place
  h_bk              // the file's block in h_buf (-1: none)
  h_root16          // FAT16's root directory: blocks rootstart onwards, not clusters
  h_isdir
  h_phys            // the card's block in h_buf
  h_write           // being written: the buffer's block changed (h_dirty), its entry at h_eblk, h_eoff
  h_dirty
  h_eblk
  h_eoff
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
  nfats = 0; fatsz = 0; volstart = 0     // for writing: the FAT's copies and blocks, the volume's start
  fsinfo = 0; fsinval = FALSE             // FAT32's FSInfo block, and whether its count is unknown yet
  fatdirty = FALSE                        // fatbuf changed
  nextfree = 2                            // where to look for a free cluster
  scanidx = 0; scanlfn = 0                // scandir: the entry given to fn, and its long name's first
}

LET rdblock(b, v) = callrom(SD_READ_BLOCK, b, v) = 1
AND wrblock(b, v) = callrom(SD_WRITE_BLOCK, b, v) = 1
AND put16(v, i, x) BE { v%i := x & 255; v%(i+1) := (x >> 8) & 255 }
AND put32(v, i, x) BE { put16(v, i, x & #xFFFF); put16(v, i + 2, x >> 16) }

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
  IF mounted DO fatflush()
  mounted, fatblk, fatdirty := 0, -1, FALSE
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
  UNLESS fatbuf RESULTIS fail(fe_nomem)
  nfats, fatsz, volstart := nf, fsz, vol
  fsinfo := rootclus -> vol + get16(v, 48), 0
  fsinval, nextfree := FALSE, 2
  mounted := nclus < 65525 -> 16, 32
  RESULTIS TRUE
}

AND fatinfo() = mounted

// the FAT's block b (from the first FAT's start) in fatbuf, the one there first written if changed
AND loadfat(b) = VALOF
{ IF b = fatblk RESULTIS TRUE
  UNLESS fatflush() RESULTIS FALSE
  fatblk := -1
  UNLESS rdblock(b, fatbuf) RESULTIS fail(fe_read)
  fatblk := b
  RESULTIS TRUE
}

// fatbuf, if changed, to every copy of the FAT
AND fatflush() = VALOF
{ IF fatdirty DO
  { FOR k = 0 TO nfats - 1 UNLESS wrblock(fatblk + k * fatsz, fatbuf) RESULTIS fail(fe_write)
    fatdirty := FALSE
  }
  RESULTIS TRUE
}

// cluster c's FAT entry (FAT32's 28 bits), or -1 if it can't be read
AND fatent(c) = VALOF
{ TEST mounted = 16
  THEN { UNLESS loadfat(fatstart + (c >> 8)) RESULTIS -1
         RESULTIS get16(fatbuf, (c & 255) << 1)
       }
  ELSE { UNLESS loadfat(fatstart + (c >> 7)) RESULTIS -1
         RESULTIS get32(fatbuf, (c & 127) << 2) & #x0FFFFFFF
       }
}

AND setfat(c, x) = VALOF
{ TEST mounted = 16
  THEN { UNLESS loadfat(fatstart + (c >> 8)) RESULTIS FALSE
         put16(fatbuf, (c & 255) << 1, x)
       }
  ELSE { LET i = (c & 127) << 2
         UNLESS loadfat(fatstart + (c >> 7)) RESULTIS FALSE
         put32(fatbuf, i, x & #x0FFFFFFF | get32(fatbuf, i) & #xF0000000)    // the top 4 bits kept
       }
  fatdirty := TRUE
  RESULTIS TRUE
}

// the cluster after c in its chain, or 0 at the end (or for a bad link)
AND nextclus(c) = VALOF
{ c := fatent(c)
  IF c < 2 | c >= nclus + 2 RESULTIS 0
  RESULTIS c
}

// FAT32: the FSInfo's free count to unknown, before the first change to the FAT
AND fsunknown() = VALOF
{ LET v = VEC 127
  IF fsinval | fsinfo = 0 RESULTIS TRUE
  UNLESS rdblock(fsinfo, v) RESULTIS fail(fe_read)
  IF get32(v, 0) = #x41615252 & get32(v, 484) = #x61417272 & get32(v, 488) ~= #xFFFFFFFF DO
  { put32(v, 488, #xFFFFFFFF)
    UNLESS wrblock(fsinfo, v) RESULTIS fail(fe_write)
  }
  fsinval := TRUE
  RESULTIS TRUE
}

// a free cluster, marked as the end of a chain and linked after prev (if not 0): it, or 0
AND allocclus(prev) = VALOF
{ LET c = nextfree
  UNLESS fsunknown() RESULTIS 0
  FOR n = 1 TO nclus DO
  { LET e = 0
    IF c >= nclus + 2 DO c := 2
    e := fatent(c)
    IF e < 0 RESULTIS 0
    IF e = 0 DO
    { UNLESS setfat(c, mounted = 16 -> #xFFFF, #x0FFFFFFF) RESULTIS 0
      UNLESS prev = 0 | setfat(prev, c) RESULTIS 0
      nextfree := c + 1
      RESULTIS c
    }
    c := c + 1
  }
  RESULTIS fail(fe_full)
}

// a chain's clusters made free
AND freechain(c) = VALOF
{ UNLESS fsunknown() RESULTIS FALSE
  WHILE 2 <= c < nclus + 2 DO
  { LET n = fatent(c)
    IF n < 0 RESULTIS FALSE
    UNLESS setfat(c, 0) RESULTIS FALSE
    IF c < nextfree DO nextfree := c
    c := n
  }
  RESULTIS TRUE
}

// block k of h's file into its buffer: TRUE, or FALSE past the end of its chain (or a read failing)
AND hblock(h, k) = VALOF
{ LET b = 0
  IF h!h_bk = k RESULTIS TRUE
  UNLESS wflush(h) RESULTIS FALSE                       // (an update handle's changed block)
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
  h!h_bk, h!h_phys := -1, b
  UNLESS rdblock(b, h + h_buf) DO { fatresult2 := fe_read; RESULTIS FALSE }
  h!h_bk := k
  RESULTIS TRUE
}

AND newh(first, size, isdir) = VALOF
{ LET h = getvec(h_upb)
  UNLESS h RESULTIS fail(fe_nomem)
  IF isdir & first = 0 & mounted = 32 DO first := rootclus      // ".." of a top directory
  h!h_first, h!h_clus, h!h_cidx := first, first, 0
  h!h_size := isdir -> maxint, size
  h!h_pos, h!h_bk := 0, -1
  h!h_root16 := isdir & first = 0
  h!h_isdir := isdir
  h!h_write, h!h_dirty := FALSE, FALSE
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
AND fatclose(h) = VALOF
{ LET ok = TRUE
  UNLESS h RESULTIS TRUE
  IF h!h_write DO
    ok := wflush(h) & fatflush() & setent(h!h_eblk, h!h_eoff, 0, h!h_first, h!h_size)
  freevec(h)
  RESULTIS ok
}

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
  LET lsum, e, lfirst = -1, 0, 0
  { LET p = e << 5
    LET v, o, c = h + h_buf, p & 511, 0
    UNLESS hblock(h, p >> 9) RESULTIS FALSE
    c := v%o
    IF c = 0 RESULTIS FALSE               // the end
    TEST c = #xE5 THEN lsum := -1         // deleted
    ELSE TEST (v%(o + 11) & #x3F) = #x0F
    THEN { LET seq = c & #x1F             // a piece of a long name: 13 characters
           IF (c & #x40) ~= 0 DO long%0, lfirst := (seq * 13 > 255 -> 255, seq * 13), e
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
           scanidx := e
           scanlfn := lsum = sum83(v, o) & long%0 > 0 -> lfirst, e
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
  UNLESS h RESULTIS 0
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
    UNLESS h RESULTIS 0
  } REPEAT
}

// fatdir's: each entry to the caller's fn, but . and ..: fn(name, attributes, size, written), written being
// the FAT date << 16 | the FAT time (31/12/2026; fatdatestr shows it)
AND listone(v, o, name, short, arg) = VALOF
{ UNLESS v%o = '.' DO
  { (arg!0)(name, v%(o + 11), get32(v, o + 28), get16(v, o + 24) << 16 | get16(v, o + 22))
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

// ---------------------------------------------------------------- writing (04/12/2026, step 6)

// directory entry e of directory h: its block on the card (h's buffer holds it), or 0
AND entblock(h, e) = hblock(h, e >> 4) -> h!h_phys, 0

// now as FAT has it: v!0 the date, (year - 1980) << 9 | month << 5 | day; v!1 the time, hour << 11 |
// minute << 5 | second / 2; from the calendar clock, or fat_date and 0
AND fatnow(v) BE
{ LET c = VEC 6
  TEST rtcget(c) & c!0 >= 1980 THEN
    v!0, v!1 := (c!0 - 1980) << 9 | c!1 << 5 | c!2, c!3 << 11 | c!4 << 5 | c!5 / 2
  ELSE v!0, v!1 := fat_date, 0
}

// the entry at block b, byte o: its first cluster and size (and, for a new one, its 32 bytes from ent)
AND setent(b, o, ent, first, size) = VALOF
{ LET v = VEC 127
  LET t = VEC 1
  fatnow(t)
  UNLESS rdblock(b, v) RESULTIS fail(fe_read)
  IF ent DO FOR i = 0 TO 31 DO v%(o + i) := ent%i
  put16(v, o + 20, first >> 16)
  put16(v, o + 26, first & #xFFFF)
  put32(v, o + 28, size)
  put16(v, o + 22, t!1)                   // written: the time and date
  put16(v, o + 24, t!0)
  v%(o + 11) := v%(o + 11) | #x20         // archive
  UNLESS wrblock(b, v) RESULTIS fail(fe_write)
  RESULTIS TRUE
}

// a new entry's 32 bytes in e: no name yet, the attributes attr, the dates; cluster and size 0
AND newent(e, attr) BE
{ LET t = VEC 1
  fatnow(t)
  FOR i = 0 TO 31 DO e%i := 0
  e%11 := attr
  put16(e, 14, t!1)                       // created: the time and date
  put16(e, 16, t!0)
  put16(e, 18, t!0)                       // accessed
  put16(e, 22, t!1)                       // written
  put16(e, 24, t!0)
}

// the name as an entry's 11 bytes and its case flags (byte 12) in e, the rest of e as it was: TRUE, or
// FALSE if it isn't 8.3 (then e's name bytes are spoilt)
AND make83(name, e) = VALOF
{ LET n, part, lower, upper = 0, 0, 0, 0     // part: 0 the name, 1 the extension
  FOR i = 0 TO 10 DO e%i := ' '
  FOR i = 1 TO name%0 DO
  { LET c = name%i
    TEST c = '.'
    THEN { IF part = 1 | n = 0 RESULTIS FALSE
           part, n := 1, 0
         }
    ELSE { UNLESS 'A' <= c <= 'Z' | 'a' <= c <= 'z' | '0' <= c <= '9' | c = '_' | c = '-' | c = '$' |
                  c = '~' | c = '!' | c = '#' | c = '%' | c = '&' | c = '(' | c = ')' | c = '@' |
                  c = '{' | c = '}' | c = '^' | c = '`' | c = '*'' RESULTIS FALSE
           IF n >= (part = 0 -> 8, 3) RESULTIS FALSE
           TEST 'a' <= c <= 'z' THEN { lower := lower | 1 << part; c := c - 32 }
           ELSE IF 'A' <= c <= 'Z' DO upper := upper | 1 << part
           e%(part * 8 + n) := c
           n := n + 1
         }
  }
  IF e%0 = ' ' | part = 1 & n = 0 RESULTIS FALSE
  IF e%0 = #xE5 DO e%0 := #x05
  IF (lower & upper) ~= 0 RESULTIS FALSE   // mixed case in a part needs a long name
  e%12 := (lower & 1) << 3 | (lower & 2) << 3
  RESULTIS TRUE
}

// whether name can be a long name: 1-255 characters, none below 32 nor any of " * / : < > ? \ | (or 127),
// not ending in a space or a dot (so not . or ..)
AND longok(name) = VALOF
{ LET n = name%0
  UNLESS 0 < n <= 255 RESULTIS FALSE
  IF name%n = ' ' | name%n = '.' RESULTIS FALSE
  FOR i = 1 TO n
  { LET c = name%i
    IF c < 32 | c = 127 | c = '"' | c = '**' | c = '/' | c = ':' | c = '<' | c = '>' | c = '?' |
       c = '\' | c = '|' RESULTIS FALSE
  }
  RESULTIS TRUE
}

// for alias's search: TRUE if the entry's 11 name bytes are arg's
AND samebytes(v, o, name, short, arg) = VALOF
{ FOR i = 0 TO 10 UNLESS v%(o + i) = arg%i RESULTIS FALSE
  RESULTIS TRUE
}

// an 8.3 alias for the long name in directory d, as Windows makes them, in e's 11 name bytes (its case
// flags 0): the name in capitals without spaces and dots but the last, other characters an 8.3 name can't
// have as _, up to 8 and 3 characters; that alone if nothing was lost and no entry has it, else the
// first of NAME~1 ... NAME~4 (the name cut to fit), then NA1A2B~1 ... (two characters and four hex digits
// of a hash of the long name, so that many similar names don't each try every number), that no entry
// has: TRUE, or FALSE
AND alias(d, name, e) = VALOF
{ LET b = VEC 64                          // the base and the extension, cleaned
  LET x = VEC 1
  LET nb, nx, lossy, i, dot = 0, 0, FALSE, 1, 0
  WHILE i <= name%0 & name%i = '.' DO { i := i + 1; lossy := TRUE }       // leading dots
  FOR k = i TO name%0 IF name%k = '.' DO dot := k                         // the last
  FOR k = i TO name%0
  { LET c = name%k
    IF k = dot LOOP
    IF c = ' ' | c = '.' DO { lossy := TRUE; LOOP }
    IF 'a' <= c <= 'z' DO c := c - 32
    IF c > 127 | c = '+' | c = ',' | c = ';' | c = '=' | c = '[' | c = ']' DO { c := '_'; lossy := TRUE }
    TEST dot > 0 & k > dot
    THEN TEST nx < 3 THEN { nx := nx + 1; x%nx := c } ELSE lossy := TRUE
    ELSE TEST nb < 8 THEN { nb := nb + 1; b%nb := c } ELSE lossy := TRUE
  }
  IF nb = 0 DO { nb := 1; b%1 := '_'; lossy := TRUE }
  e%12 := 0
  FOR k = 0 TO 999999
  { LET t = VEC 2                         // ~k
    LET nt, m = 0, k
    IF k = 0 & lossy LOOP
    IF k = 5 DO                           // the hashed basis from here: ~1 again
    { LET hash = 0
      FOR j = 1 TO name%0 DO hash := (hash * 31 + name%j) & #xFFFF
      IF nb > 2 DO nb := 2
      FOR j = 3 TO 0 BY -1 DO { nb := nb + 1; b%nb := "0123456789ABCDEF"%(((hash >> (4 * j)) & 15) + 1) }
    }
    IF k > 4 DO m := k - 4
    IF k > 0 DO
    { LET digits = VEC 6
      LET nd = 0
      WHILE m > 0 DO { nd := nd + 1; digits!nd := '0' + m REM 10; m := m / 10 }   // (m: k, or k - 4)
      nt := 1; t%1 := '~'
      FOR j = nd TO 1 BY -1 DO { nt := nt + 1; t%nt := digits!j }
    }
    FOR j = 0 TO 10 DO e%j := ' '
    FOR j = 1 TO (nb > 8 - nt -> 8 - nt, nb) DO e%(j - 1) := b%j
    FOR j = 1 TO nt DO e%((nb > 8 - nt -> 8 - nt, nb) + j - 1) := t%j
    FOR j = 1 TO nx DO e%(7 + j) := x%j
    fatresult2 := 0
    UNLESS scandir(d, samebytes, e) DO RESULTIS fatresult2 = fe_read -> 0, TRUE
  }
  RESULTIS fail(fe_exists)
}

// n free entries in a row in directory h (0x00 or 0xE5), the directory made a cluster longer as often as
// it needs: the first's number, or -1
AND freeents(h, n) = VALOF
{ LET e, run = 0, 0
  { LET p = e << 5
    LET c = 0
    UNLESS hblock(h, p >> 9) DO
    { LET last = h!h_first
      IF h!h_root16 | fatresult2 = fe_read RESULTIS fail(fe_full) - 1
      WHILE nextclus(last) DO last := nextclus(last)
      c := allocclus(last)
      UNLESS c RESULTIS -1
      FOR i = 0 TO 127 DO (h + h_buf)!i := 0
      FOR k = 0 TO spc - 1 UNLESS wrblock(datastart + ((c - 2) << spcshift) + k, h + h_buf) RESULTIS fail(fe_write) - 1
      h!h_bk, h!h_clus, h!h_cidx := -1, h!h_first, 0
      UNLESS fatflush() RESULTIS -1
      LOOP                                // e again, in the new cluster
    }
    c := (h + h_buf)%(p & 511)
    TEST c = 0 | c = #xE5
    THEN { run := run + 1
           IF run = n RESULTIS e - n + 1
         }
    ELSE run := 0
    e := e + 1
  } REPEAT
}

// directory d's entry e set to the 32 bytes at ent: TRUE, or FALSE
AND putent(d, e, ent) = VALOF
{ LET v = VEC 127
  LET b, o = entblock(d, e), (e & 15) << 5
  UNLESS b & rdblock(b, v) RESULTIS fail(fe_read)
  FOR i = 0 TO 31 DO v%(o + i) := ent%i
  UNLESS wrblock(b, v) RESULTIS fail(fe_write)
  RESULTIS TRUE
}

// a new entry named name in directory d, from ent (its bytes 11-31; the name and case flags are set
// here): an 8.3 entry if the name is 8.3, else a long name's pieces before an alias's entry. Its number
// (the 8.3 entry's), or -1
AND addentry(d, name, ent) = VALOF
{ LET piece = VEC 7
  LET count, e, sum = 0, 0, 0
  UNLESS make83(name, ent) DO
  { UNLESS longok(name) RESULTIS fail(fe_badname) - 1
    UNLESS alias(d, name, ent) RESULTIS -1
    count := (name%0 + 12) / 13           // 13 characters an entry
  }
  e := freeents(d, count + 1)
  IF e < 0 RESULTIS -1
  sum := sum83(ent, 0)
  FOR k = 0 TO count - 1                  // the last piece first
  { LET seq = count - k
    FOR i = 0 TO 31 DO piece%i := 0
    piece%0 := k = 0 -> seq | #x40, seq
    piece%11, piece%13 := #x0F, sum
    FOR j = 0 TO 12
    { LET n = (seq - 1) * 13 + j + 1
      put16(piece, (j < 5 -> 1 + 2 * j, j < 11 -> 4 + 2 * j, 6 + 2 * j),
            (n <= name%0 -> name%n, n = name%0 + 1 -> 0, #xFFFF))
    }
    UNLESS putent(d, e + k, piece) RESULTIS -1
  }
  UNLESS putent(d, e + count, ent) RESULTIS -1
  RESULTIS e + count
}

// path split into its directory, opened (a handle, or 0), and its last part in name
AND opendirof(path, name) = VALOF
{ LET d = VEC 64
  LET j, n, h = 0, 0, 0
  FOR i = 1 TO path%0 IF path%i = '/' | path%i = '\' DO j := i
  FOR i = 1 TO j - 1 DO d%i := path%i
  d%0 := j > 0 -> j - 1, 0
  FOR i = j + 1 TO path%0 IF n < 255 DO { n := n + 1; name%n := path%i }
  name%0 := n
  IF n = 0 RESULTIS fail(fe_badname)
  h := fatopen(d)
  UNLESS h RESULTIS 0
  UNLESS h!h_isdir DO { fatclose(h); RESULTIS fail(fe_notfound) }
  RESULTIS h
}

AND fatcreate(path) = VALOF
{ LET name = VEC 64
  LET ent = VEC 8
  LET arg = VEC 3
  LET d, e, b, h = 0, 0, 0, 0
  UNLESS mountfirst() RESULTIS 0
  d := opendirof(path, name)
  UNLESS d RESULTIS 0
  arg!0 := name
  fatresult2 := 0
  TEST scandir(d, match, arg)
  THEN { IF (arg!3 & #x11) ~= 0 DO { fatclose(d); RESULTIS fail(fe_denied) }   // a directory, read-only
         e := scanidx
         b := entblock(d, e)
         UNLESS b & setent(b, (e & 15) << 5, 0, 0, 0) & freechain(arg!1) & fatflush() DO { fatclose(d); RESULTIS 0 }
       }
  ELSE { IF fatresult2 = fe_read DO { fatclose(d); RESULTIS 0 }
         newent(ent, #x20)                // archive
         e := addentry(d, name, ent)
         IF e < 0 DO { fatclose(d); RESULTIS 0 }
         b := entblock(d, e)
         UNLESS b DO { fatclose(d); RESULTIS 0 }
       }
  fatclose(d)
  h := newh(0, 0, FALSE)
  UNLESS h RESULTIS 0
  h!h_write, h!h_eblk, h!h_eoff := TRUE, b, (e & 15) << 5
  RESULTIS h
}

// a write handle's buffer to the card if changed
AND wflush(h) = VALOF
{ IF h!h_dirty DO
  { UNLESS wrblock(h!h_phys, h + h_buf) RESULTIS fail(fe_write)
    h!h_dirty := FALSE
  }
  RESULTIS TRUE
}

// a write handle's buffer for its block k (k at most one past its last): the chain followed, clusters
// added at its end as needed; a block holding data read (an update handle's), a new one zeroed
AND wblock(h, k) = VALOF
{ LET ci = k >> spcshift
  IF h!h_bk = k RESULTIS TRUE
  UNLESS wflush(h) RESULTIS FALSE
  IF h!h_first = 0 DO
  { LET c = allocclus(0)
    UNLESS c RESULTIS FALSE
    h!h_first, h!h_clus, h!h_cidx := c, c, 0
  }
  IF ci < h!h_cidx | h!h_clus = 0 DO h!h_clus, h!h_cidx := h!h_first, 0   // back: from the start
  WHILE h!h_cidx < ci DO
  { LET c = nextclus(h!h_clus)
    UNLESS c DO c := allocclus(h!h_clus)
    UNLESS c RESULTIS FALSE
    h!h_clus, h!h_cidx := c, h!h_cidx + 1
  }
  h!h_phys := datastart + ((h!h_clus - 2) << spcshift) + (k & (spc - 1))
  h!h_bk := -1
  TEST (k << 9) < h!h_size
  THEN UNLESS rdblock(h!h_phys, h + h_buf) RESULTIS fail(fe_read)
  ELSE FOR i = 0 TO 127 DO (h + h_buf)!i := 0
  h!h_bk := k
  RESULTIS TRUE
}

AND fatwrch(h, ch) = VALOF
{ LET p = h!h_pos
  UNLESS h!h_write RESULTIS fail(fe_denied)
  UNLESS wblock(h, p >> 9) RESULTIS FALSE
  (h + h_buf)%(p & 511) := ch
  h!h_dirty, h!h_pos := TRUE, p + 1
  IF p + 1 > h!h_size DO h!h_size := p + 1
  RESULTIS TRUE
}

AND fatwrite(h, v, n) = VALOF
{ LET done = 0
  UNLESS h!h_write RESULTIS fail(fe_denied)
  WHILE done < n DO
  { LET p = h!h_pos
    LET k = 512 - (p & 511)
    LET buf, o = h + h_buf, p & 511
    IF k > n - done DO k := n - done
    UNLESS wblock(h, p >> 9) BREAK
    FOR i = 0 TO k - 1 DO buf%(o + i) := v%(done + i)
    h!h_dirty, h!h_pos, done := TRUE, p + k, done + k
    IF h!h_pos > h!h_size DO h!h_size := h!h_pos
  }
  RESULTIS done
}

// an existing file for reading and writing (07/12/2026): its handle, from its start, or 0
AND fatupdate(path) = VALOF
{ LET name = VEC 64
  LET arg = VEC 3
  LET d, e, b, h = 0, 0, 0, 0
  UNLESS mountfirst() RESULTIS 0
  d := opendirof(path, name)
  UNLESS d RESULTIS 0
  arg!0 := name
  fatresult2 := 0
  UNLESS scandir(d, match, arg) DO
  { fatclose(d)
    RESULTIS fail(fatresult2 = fe_read -> fe_read, fe_notfound)
  }
  IF (arg!3 & #x11) ~= 0 DO { fatclose(d); RESULTIS fail(fe_denied) }   // a directory, read-only
  e := scanidx
  b := entblock(d, e)
  fatclose(d)
  UNLESS b RESULTIS 0
  h := newh(arg!1, arg!2, FALSE)
  UNLESS h RESULTIS 0
  h!h_write, h!h_eblk, h!h_eoff := TRUE, b, (e & 15) << 5
  RESULTIS h
}

AND fatseek(h, pos) = VALOF
{ UNLESS 0 <= pos <= h!h_size RESULTIS FALSE
  h!h_pos := pos
  RESULTIS TRUE
}

AND fatdelete(path) = VALOF
{ LET name = VEC 64
  LET arg = VEC 3
  LET d, first, last = 0, 0, 0
  UNLESS mountfirst() RESULTIS FALSE
  d := opendirof(path, name)
  UNLESS d RESULTIS FALSE
  arg!0 := name
  fatresult2 := 0
  UNLESS scandir(d, match, arg) DO
  { fatclose(d)
    RESULTIS fail(fatresult2 = fe_read -> fe_read, fe_notfound)
  }
  first, last := scanlfn, scanidx
  IF (arg!3 & #x01) ~= 0 DO { fatclose(d); RESULTIS fail(fe_denied) }     // read-only
  IF (arg!3 & #x10) ~= 0 DO                                                // a directory: only if empty
  { LET h = newh(arg!1, 0, TRUE)
    LET full = 0
    UNLESS h DO { fatclose(d); RESULTIS FALSE }
    fatresult2 := 0
    full := scandir(h, notdot, 0)
    fatclose(h)
    IF full | fatresult2 = fe_read DO { fatclose(d); RESULTIS fail((full -> fe_notempty, fe_read)) }
  }
  FOR e = first TO last DO                // the long name's pieces and the entry
  { LET v = VEC 127
    LET b = entblock(d, e)
    UNLESS b & rdblock(b, v) DO { fatclose(d); RESULTIS fail(fe_read) }
    v%((e & 15) << 5) := #xE5
    UNLESS wrblock(b, v) DO { fatclose(d); RESULTIS fail(fe_write) }
  }
  fatclose(d)
  RESULTIS freechain(arg!1) & fatflush()
}

// fatdelete's test of a directory: TRUE at an entry but . and ..
AND notdot(v, o, name, short, arg) = v%o ~= '.'

// cluster c as a directory's first cluster: 0 for the root (as a directory's .. has it)
AND dirclus(c) = mounted = 32 & c = rootclus -> 0, c

AND fatmkdir(path) = VALOF
{ LET name = VEC 64
  LET ent = VEC 8
  LET arg = VEC 3
  LET v = VEC 127
  LET d, c, e = 0, 0, 0
  UNLESS mountfirst() RESULTIS FALSE
  d := opendirof(path, name)
  UNLESS d RESULTIS FALSE
  arg!0 := name
  fatresult2 := 0
  IF scandir(d, match, arg) DO { fatclose(d); RESULTIS fail(fe_exists) }
  IF fatresult2 = fe_read | NOT longok(name) DO { fatclose(d); RESULTIS fail(fatresult2 = fe_read -> fe_read, fe_badname) }
  c := allocclus(0)                       // its cluster: . and .., the rest empty
  UNLESS c DO { fatclose(d); RESULTIS FALSE }
  FOR i = 0 TO 127 DO v!i := 0
  FOR k = 1 TO spc - 1 UNLESS wrblock(datastart + ((c - 2) << spcshift) + k, v) DO { fatclose(d); RESULTIS fail(fe_write) }
  FOR k = 0 TO 1
  { newent(v + 8 * k, #x10)
    FOR i = 0 TO 10 DO (v + 8 * k)%i := i <= k -> '.', ' '
  }
  put16(v, 26, c & #xFFFF); put16(v, 20, c >> 16)
  e := dirclus(d!h_first)
  put16(v, 32 + 26, e & #xFFFF); put16(v, 32 + 20, e >> 16)
  UNLESS wrblock(datastart + ((c - 2) << spcshift), v) DO { fatclose(d); RESULTIS fail(fe_write) }
  UNLESS fatflush() DO { fatclose(d); RESULTIS FALSE }
  newent(ent, #x10)
  put16(ent, 26, c & #xFFFF); put16(ent, 20, c >> 16)
  e := addentry(d, name, ent)
  fatclose(d)
  IF e < 0 DO { LET why = fatresult2
                freechain(c); fatflush()
                RESULTIS fail(why)
              }
  RESULTIS TRUE
}

AND fatrename(from, to) = VALOF
{ LET name = VEC 64
  AND name2 = VEC 64
  LET ent = VEC 8
  LET arg = VEC 3
  LET v = VEC 127
  LET d, d2, first, last, isdir, c = 0, 0, 0, 0, FALSE, 0
  UNLESS mountfirst() RESULTIS FALSE
  d := opendirof(from, name)
  UNLESS d RESULTIS FALSE
  arg!0 := name
  fatresult2 := 0
  UNLESS scandir(d, match, arg) DO
  { fatclose(d)
    RESULTIS fail(fatresult2 = fe_read -> fe_read, fe_notfound)
  }
  first, last, c, isdir := scanlfn, scanidx, arg!1, (arg!3 & #x10) ~= 0
  UNLESS entblock(d, last) DO { fatclose(d); RESULTIS FALSE }
  FOR i = 0 TO 31 DO ent%i := (d + h_buf)%(((last & 15) << 5) + i)     // its attributes, dates, cluster, size
  d2 := opendirof(to, name2)
  UNLESS d2 DO { fatclose(d); RESULTIS FALSE }
  arg!0 := name2
  fatresult2 := 0
  IF scandir(d2, match, arg) DO
    UNLESS d!h_first = d2!h_first & scanidx = last DO   // to is from itself: a change of case
    { fatclose(d); fatclose(d2); RESULTIS fail(fe_exists) }
  IF fatresult2 = fe_read DO { fatclose(d); fatclose(d2); RESULTIS FALSE }
  IF isdir & d!h_first ~= d2!h_first DO   // a directory moved: not into itself or below it
  { LET p = dirclus(d2!h_first)
    FOR k = 1 TO 1000                     // up through the ..s to the root
    { IF p = c DO { fatclose(d); fatclose(d2); RESULTIS fail(fe_denied) }
      IF p = 0 BREAK
      UNLESS rdblock(datastart + ((p - 2) << spcshift), v) DO { fatclose(d); fatclose(d2); RESULTIS fail(fe_read) }
      p := dirclus(get16(v, 32 + 26) | get16(v, 32 + 20) << 16)
    }
  }
  IF addentry(d2, name2, ent) < 0 DO { fatclose(d); fatclose(d2); RESULTIS FALSE }
  FOR e = first TO last DO                // the old entry and its long name's pieces
  { LET b = entblock(d, e)
    UNLESS b & rdblock(b, v) DO { fatclose(d); fatclose(d2); RESULTIS fail(fe_read) }
    v%((e & 15) << 5) := #xE5
    UNLESS wrblock(b, v) DO { fatclose(d); fatclose(d2); RESULTIS fail(fe_write) }
  }
  IF isdir & d!h_first ~= d2!h_first DO   // its .. to the new parent
  { LET b = datastart + ((c - 2) << spcshift)
    LET p = dirclus(d2!h_first)
    UNLESS rdblock(b, v) DO { fatclose(d); fatclose(d2); RESULTIS fail(fe_read) }
    put16(v, 32 + 26, p & #xFFFF); put16(v, 32 + 20, p >> 16)
    UNLESS wrblock(b, v) DO { fatclose(d); fatclose(d2); RESULTIS fail(fe_write) }
  }
  fatclose(d); fatclose(d2)
  RESULTIS TRUE
}
