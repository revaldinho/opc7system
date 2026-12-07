// fatdirs.b - fat.b's long names for new files, directories made and deleted, and renaming (07/12/2026), on
// a test card image: files with long names (and their 8.3 aliases, NAME~1.EXT), a directory filled with
// them past several clusters, directories made, files and directories renamed and moved (a directory's ..
// followed after its move), empty directories deleted, and the errors; all read back after mounting the
// card again. fatdirs.sdcheck then has fsck.fat and mtools look at the card image the run leaves.
GET "libhdr"
GET "opc7sys"

GLOBAL { nents: ug2 }

LET why() = VALOF SWITCHON fatresult2 INTO
{ CASE fe_notfound: RESULTIS "not found"
  CASE fe_read: RESULTIS "a read failed"
  CASE fe_full: RESULTIS "full"
  CASE fe_badname: RESULTIS "bad name"
  CASE fe_denied: RESULTIS "denied"
  CASE fe_write: RESULTIS "a write failed"
  CASE fe_exists: RESULTIS "exists"
  CASE fe_notempty: RESULTIS "not empty"
  DEFAULT: RESULTIS "?"
}

AND writestr(path, s) BE
{ LET h = fatcreate(path)
  UNLESS h DO { writef("create %s: %s*n", path, why()); RETURN }
  FOR i = 1 TO s%0 UNLESS fatwrch(h, s%i) DO { writef("write %s: %s*n", path, why()); RETURN }
  UNLESS fatclose(h) DO writef("close %s: %s*n", path, why())
}

AND show(path) BE
{ LET h = fatopen(path)
  LET ch = 0
  UNLESS h DO { writef("%s: %s*n", path, why()); RETURN }
  writef("%s: ", path)
  { ch := fatrdch(h)
    IF ch = endstreamch BREAK
    wrch(ch)
  } REPEAT
  fatclose(h)
}

AND showent(name, attr, size) BE
{ writef("  %s", name)
  TEST (attr & #x10) ~= 0 THEN writes("/") ELSE writef(" %n", size)
  newline()
}

AND list(path) BE
{ LET n = 0
  writef("%s:*n", (path%0 = 0 -> "/", path))
  n := fatdir(path, showent)
  IF n < 0 DO writef("  %s*n", why())
}

AND countent(name, attr, size) BE nents := nents + 1
AND ents(path) = VALOF { nents := 0; fatdir(path, countent); RESULTIS nents }

AND ok(what, done) BE TEST done THEN writef("%s: done*n", what) ELSE writef("%s: %s*n", what, why())

AND expect(what, done, want) BE
  writef("%s: %s*n", what, (NOT done & fatresult2 = want -> "refused, as it should be", done -> "ALLOWED", why()))

// a name with a number: s := prefix and n
AND numbered(s, prefix, n) = VALOF
{ FOR i = 0 TO prefix%0 DO s%i := prefix%i
  s%(s%0 + 1), s%(s%0 + 2) := '0' + n / 10, '0' + n REM 10
  s%0 := s%0 + 2
  RESULTIS s
}

AND readback() BE
{ list("")
  list("NEWDIR")
  writef("NEWDIR/Lots of files: %n entries*n", ents("NEWDIR/Lots of files"))
  show("NEWDIR/Lots of files/Long file name number 00.txt")
  show("NEWDIR/Lots of files/long file name number 09.TXT")
  show("Renamed.TXT")
  show("NEWDIR/Mixed.txt")
  show("Inner moved/f.txt")
  show("Inner moved/../HELLO.TXT")              // its .. is the root now
  show("SUBDIR/Moved to subdir/../INNER.TXT")   // and this one's SUBDIR
  show("SUBDIR/Moved to subdir/f2.txt")
}

LET start() = VALOF
{ LET s = VEC 20
  initstreams()
  writes("fatdirs*n")
  UNLESS fatmount() DO { writef("mount: %s*n", why()); RESULTIS 1 }
  writef("FAT%n*n", fatinfo())
  writes("-- long names*n")
  writestr("A new long name.txt", "a long name*n")
  writestr("Mixed.txt", "mixed case*n")
  writestr("two words", "no extension*n")
  writestr("lower.txt", "8.3 in lower case*n")
  writestr(".hidden", "a leading dot*n")
  writestr("a+b=c.txt", "characters an 8.3 name can't have*n")
  writestr("Long name 1.txt", "the first*n")
  writestr("Long name 2.txt", "the second*n")
  writestr("A name of more than thirteen characters, in four pieces.text", "four pieces*n")
  writestr("MIXED.TXT", "the same file as Mixed.txt*n")    // names match without regard to case
  show("mixed.txt")
  show("A NEW LONG NAME.TXT")
  show("LONGNA~2.TXT")                                    // an alias opens the file too
  writes("-- directories*n")
  ok("mkdir NEWDIR", fatmkdir("NEWDIR"))
  ok("mkdir NEWDIR/Inner dir", fatmkdir("NEWDIR/Inner dir"))
  ok("mkdir NEWDIR/Lots of files", fatmkdir("NEWDIR/Lots of files"))
  writestr("NEWDIR/Inner dir/f.txt", "in Inner dir*n")
  FOR i = 0 TO 9 DO                                       // 3 entries each: past one cluster
    writestr(numbered(s, "NEWDIR/Lots of files/Long file name number ", i), "one of twenty*n")
  FOR i = 0 TO 9 DO
  { LET p = VEC 20
    numbered(p, "NEWDIR/Lots of files/Long file name number ", i)
    p%0 := p%0 + 4; p%(p%0 - 3), p%(p%0 - 2), p%(p%0 - 1), p%(p%0) := '.', 't', 'x', 't'
    writestr(p, "one of twenty*n")
  }
  ok("mkdir NEWDIR/To move", fatmkdir("NEWDIR/To move"))
  writestr("NEWDIR/To move/f2.txt", "in a directory moved*n")
  expect("mkdir newdir", fatmkdir("newdir"), fe_exists)
  expect("mkdir HELLO.TXT", fatmkdir("HELLO.TXT"), fe_exists)
  expect("mkdir NOSUCH/X", fatmkdir("NOSUCH/X"), fe_notfound)
  expect("mkdir bad:name", fatmkdir("bad:name"), fe_badname)
  expect("create what?.txt", fatcreate("what?.txt") ~= 0, fe_badname)
  expect("create ends with a dot.", fatcreate("ends with a dot.") ~= 0, fe_badname)
  writes("-- renaming*n")
  ok("ren A new long name.txt renamed.txt", fatrename("A new long name.txt", "renamed.txt"))
  ok("ren renamed.txt Renamed.TXT", fatrename("renamed.txt", "Renamed.TXT"))       // a change of case
  ok("ren Mixed.txt NEWDIR/Mixed.txt", fatrename("Mixed.txt", "NEWDIR/Mixed.txt")) // moved
  ok("ren NEWDIR/Inner dir Inner moved", fatrename("NEWDIR/Inner dir", "Inner moved"))  // a directory up
  ok("ren NEWDIR/To move SUBDIR/Moved to subdir", fatrename("NEWDIR/To move", "SUBDIR/Moved to subdir"))  // across
  expect("ren two words HELLO.TXT", fatrename("two words", "HELLO.TXT"), fe_exists)
  expect("ren NEWDIR NEWDIR/Lots of files/x", fatrename("NEWDIR", "NEWDIR/Lots of files/x"), fe_denied)
  expect("ren NEWDIR NEWDIR/y", fatrename("NEWDIR", "NEWDIR/y"), fe_denied)
  expect("ren nothere.txt x.txt", fatrename("nothere.txt", "x.txt"), fe_notfound)
  expect("ren lower.txt a|b", fatrename("lower.txt", "a|b"), fe_badname)
  writes("-- deleting*n")
  expect("delete NEWDIR", fatdelete("NEWDIR"), fe_notempty)
  ok("mkdir Empty one", fatmkdir("Empty one"))
  ok("delete Empty one", fatdelete("Empty one"))
  ok("delete two words", fatdelete("two words"))
  ok("delete LONGNA~1.TXT", fatdelete("LONGNA~1.TXT"))   // by its alias: the long name's pieces go too
  writes("-- read back*n")
  readback()
  writes("-- after mounting again*n")
  UNLESS fatmount() DO { writef("mount: %s*n", why()); RESULTIS 1 }
  readback()
  RESULTIS 0
}
