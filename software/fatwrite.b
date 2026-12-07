// fatwrite.b - fat.b's writing (04/12/2026, ../doc/storage.md step 6), on a test card image: files made,
// overwritten (a long one by a short one, so its clusters are freed), written large (many clusters),
// deleted (one with a long name), a directory filled past its first cluster, the errors, and a file
// written through an SD: stream; all read back, and again after mounting the card afresh.
// fatwrite.sdcheck then has fsck.fat and mtools look at the card image the run leaves.
GET "libhdr"
GET "opc7sys"

GLOBAL { nents: ug2 }
MANIFEST { bigsize = 70000 }

LET bigbyte(i) = (i * 13 + i / 509) & 255

AND why() = VALOF SWITCHON fatresult2 INTO
{ CASE fe_nocard: RESULTIS "no card"
  CASE fe_nofs: RESULTIS "no filesystem"
  CASE fe_notfound: RESULTIS "not found"
  CASE fe_read: RESULTIS "a read failed"
  CASE fe_full: RESULTIS "full"
  CASE fe_badname: RESULTIS "a bad name"
  CASE fe_denied: RESULTIS "denied"
  CASE fe_write: RESULTIS "a write failed"
  DEFAULT: RESULTIS "?"
}

AND writestr(path, s) = VALOF
{ LET h = fatcreate(path)
  UNLESS h DO { writef("create %s: %s*n", path, why()); RESULTIS FALSE }
  FOR i = 1 TO s%0 UNLESS fatwrch(h, s%i) DO { writef("write %s: %s*n", path, why()); RESULTIS FALSE }
  UNLESS fatclose(h) DO { writef("close %s: %s*n", path, why()); RESULTIS FALSE }
  RESULTIS TRUE
}

AND show(path) BE
{ LET h = fatopen(path)
  LET ch = 0
  UNLESS h DO { writef("%s: %s*n", path, why()); RETURN }
  writef("%s (%n): ", path, fatsize(h))
  { ch := fatrdch(h)
    IF ch = endstreamch BREAK
    wrch(ch)
  } REPEAT
  fatclose(h)
}

AND writebig(path, n) = VALOF
{ LET v = VEC 250                         // 1000 bytes a time
  LET h = fatcreate(path)
  LET p = 0
  UNLESS h DO { writef("create %s: %s*n", path, why()); RESULTIS FALSE }
  WHILE p < n DO
  { LET k = n - p > 1000 -> 1000, n - p
    FOR i = 0 TO k - 1 DO v%i := bigbyte(p + i)
    UNLESS fatwrite(h, v, k) = k DO { writef("write %s: %s*n", path, why()); RESULTIS FALSE }
    p := p + k
  }
  UNLESS fatclose(h) DO { writef("close %s: %s*n", path, why()); RESULTIS FALSE }
  RESULTIS TRUE
}

AND checkbig(path, n) BE
{ LET v = VEC 250
  LET h = fatopen(path)
  LET p, bad = 0, 0
  UNLESS h DO { writef("%s: %s*n", path, why()); RETURN }
  UNLESS fatsize(h) = n DO writef("%s: size %n, expected %n*n", path, fatsize(h), n)
  { LET k = fatread(h, v, 1000)
    IF k = 0 BREAK
    FOR i = 0 TO k - 1 UNLESS v%i = bigbyte(p + i) DO bad := bad + 1
    p := p + k
  } REPEAT
  fatclose(h)
  writef("%s: %n bytes read back, %n wrong*n", path, p, bad)
}

AND ents(path) = VALOF { nents := 0; RESULTIS fatdir(path, countent) }
AND countent(name, attr, size) BE nents := nents + 1

AND expect(what, ok) BE writef("%s: %s*n", what, ok -> "refused, as it should be", "ALLOWED")

AND readback() BE
{ show("NEW.TXT")
  show("hello.txt")
  show("subdir/stream.txt")
  checkbig("SUBDIR/big.dat", bigsize)
  checkbig("subdir/Deeper/small.dat", 600)
  writef("root: %n entries; SUBDIR/Deeper: %n entries*n", ents(""), ents("SUBDIR/Deeper"))
  show("subdir/deeper/n39.txt")
  show("SUBDIR/Deeper/end.txt")
  writef("A long file name.txt: %s; F05.TXT: %s*n", fatopen("A long file name.txt") -> "still there", "gone",
         fatopen("F05.TXT") -> "still there", "gone")
}

LET start() = VALOF
{ LET s = 0
  initstreams()
  writes("fatwrite*n")
  UNLESS fatmount() DO { writef("mount: %s*n", why()); RESULTIS 1 }
  writef("FAT%n*n", fatinfo())
  writestr("NEW.TXT", "Written by the OPC7 system.*n")
  writestr("HELLO.TXT", "Hello, overwritten.*n")
  writebig("SUBDIR/big.dat", bigsize)
  writebig("SUBDIR/Deeper/small.dat", 600)
  writebig("SUBDIR/Deeper/small.dat", 0)         // emptied: its cluster freed
  writebig("SUBDIR/Deeper/small.dat", 600)
  UNLESS fatdelete("A long file name.txt") DO writef("delete: %s*n", why())
  UNLESS fatdelete("f05.txt") DO writef("delete: %s*n", why())
  FOR i = 0 TO 39 DO                              // past the directory's first cluster, and its second
  { LET name = "subdir/deeper/n00.txt"
    LET s = VEC 8
    FOR k = 0 TO name%0 DO s%k := name%k
    s%16, s%17 := '0' + i / 10, '0' + i REM 10
    writestr(s, "one of forty*n")
  }
  expect("create *"bad:name.txt*"", fatcreate("bad:name.txt") = 0 & fatresult2 = fe_badname)   // (long names: fatdirs.b)
  expect("create *"a<b.txt*"", fatcreate("a<b.txt") = 0 & fatresult2 = fe_badname)
  expect("create SUBDIR", fatcreate("SUBDIR") = 0 & fatresult2 = fe_denied)
  expect("create NOSUCH/X.TXT", fatcreate("NOSUCH/X.TXT") = 0 & fatresult2 = fe_notfound)
  expect("delete NOTHERE.TXT", NOT fatdelete("NOTHERE.TXT") & fatresult2 = fe_notfound)
  expect("delete SUBDIR", NOT fatdelete("SUBDIR") & fatresult2 = fe_notempty)
  s := findoutput("SD:subdir/stream.txt")
  TEST s
  THEN { LET o = output()
         selectoutput(s)
         writef("Through a stream: %n + %n = %n*n", 2, 3, 2 + 3)
         endstream(s)
         selectoutput(o)
       }
  ELSE writes("findoutput SD:subdir/stream.txt: 0*n")
  writes("-- read back*n")
  readback()
  writes("-- after mounting again*n")
  UNLESS fatmount() DO { writef("mount: %s*n", why()); RESULTIS 1 }
  readback()
  RESULTIS 0
}
