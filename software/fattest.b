// fattest.b - test of fat.b and the SD: streams (04/12/2026, ../doc/storage.md step 3) on the test image
// mksdimg.py makes (FAT16 by default; SDIMG=fat32 for sysrun.sh: the same files, but the FAT type line).
// Lists directories, reads files through findinput("SD:...") and fatread, and checks what can be
// checked: the files' contents, BIG.BIN's byte pattern, the empty file, names not found.
GET "libhdr"
GET "opc7sys"
GLOBAL { bad: ug2; nfiles: ug2 + 1 }

LET check(name, got, want) BE UNLESS got = want DO
{ writef("FAIL %s: %n, expected %n*n", name, got, want)
  bad := bad + 1
}

// a directory entry: listed, but the 40 F<nn>.TXT files only counted
AND show(name, attr, size) BE
TEST name%0 = 7 & name%1 = 'F' & '0' <= name%2 <= '9'
THEN nfiles := nfiles + 1
ELSE TEST (attr & #x10) ~= 0
     THEN writef("  %s/*n", name)
     ELSE writef("  %s %n*n", name, size)

// a text file through a stream (each ends with a new line)
AND typefile(name) BE
{ LET s = findinput(name)
  LET ch = 0
  UNLESS s DO { writef("FAIL %s: not opened*n", name); bad := bad + 1; RETURN }
  writef("%s: ", name)
  selectinput(s)
  { ch := rdch()
    IF ch = endstreamch BREAK
    wrch(ch)
  } REPEAT
  endread()
}

AND pattern(i) = (i * 7 + i / 1000) & 255

AND start() = VALOF
{ LET v = VEC 300
  LET s, h, n, ch, i = 0, 0, 0, 0, 0
  bad, nfiles := 0, 0
  initstreams()
  writes("fattest*n")
  check("mount", fatmount(), TRUE)
  writef("FAT%n*n", fatinfo())

  writes("root:*n")
  n := fatdir("", show)
  writef("%n entries, %n of them F<nn>.TXT*n", n, nfiles)
  check("root", n, 45)
  writes("SUBDIR:*n")
  check("subdir", fatdir("subdir", show), 2)
  writes("SUBDIR/Deeper:*n")
  check("deeper", fatdir("/SUBDIR/deeper/", show), 1)
  check("no dir", fatdir("nothere", show), -1)
  check("no dir why", fatresult2, fe_notfound)
  check("a file", fatdir("hello.txt", show), -1)

  typefile("SD:hello.txt")
  typefile("sd:/a long FILE name.TXT")
  typefile("SD:ALONGF~1.TXT")
  typefile("SD:subdir/deeper/END.TXT")
  typefile("SD:\SUBDIR\INNER.TXT")
  typefile("SD:F39.TXT")

  // BIG.BIN: by fatread, in pieces that cross blocks and clusters
  h := fatopen("BIG.BIN")
  check("big", h ~= 0, TRUE)
  check("big size", fatsize(h), 40000)
  i := 0
  { LET got = fatread(h, v, 1000)
    IF got = 0 BREAK
    FOR k = 0 TO got - 1 UNLESS v%k = pattern(i + k) DO
    { IF bad < 10 DO writef("FAIL big byte %n: %n*n", i + k, v%k)
      bad := bad + 1
    }
    i := i + got
  } REPEAT
  check("big read", i, 40000)
  check("big end", fatrdch(h), endstreamch)
  fatclose(h)
  // and as a stream
  s := findinput("SD:big.bin")
  selectinput(s)
  i, n := 0, 0
  { ch := rdch()
    IF ch = endstreamch BREAK
    UNLESS ch = pattern(i) DO n := n + 1
    i := i + 1
  } REPEAT
  endread()
  check("big stream", i, 40000)
  check("big stream bad", n, 0)
  writef("BIG.BIN: %n bytes as the pattern*n", i)

  s := findinput("SD:EMPTY.TXT")
  check("empty", s ~= 0, TRUE)
  selectinput(s)
  check("empty end", rdch(), endstreamch)
  endread()
  check("not found", findinput("SD:nothere.txt"), 0)
  check("not found why", fatresult2, fe_notfound)
  check("not in dir", findinput("SD:subdir/hello.txt"), 0)
  check("a dir", findinput("SD:subdir"), 0)
  check("no writing a dir", findoutput("SD:subdir"), 0)   // (files can be written since step 6)
  check("UART still", findoutput("UART:") ~= 0, TRUE)
  selectinput(findinput("UART:"))

  TEST bad THEN writef("%n FAILED*n", bad) ELSE writes("PASS*n")
  RESULTIS 0
}
