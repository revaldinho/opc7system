// sddir.b - the SD card's files (04/12/2026, ../doc/storage.md step 3): the root directory and each
// directory in it, through fat.b's fatdir, with sizes; hidden and system entries marked.
GET "libhdr"
GET "opc7sys"
GLOBAL { dirs: ug2; ndirs: ug2 + 1; indent: ug2 + 2 }

LET show(name, attr, size) BE
{ FOR i = 1 TO indent DO wrch(' ')
  writes(name)
  IF (attr & #x06) ~= 0 DO writes(" (hidden)")
  TEST (attr & #x10) ~= 0
  THEN { writes("/*n")
         IF indent = 2 & ndirs < 16 DO       // a directory in the root: listed after
         { LET s = getvec(name%0 / 4 + 1)
           FOR i = 0 TO name%0 DO s%i := name%i
           dirs!ndirs := s
           ndirs := ndirs + 1
         }
       }
  ELSE writef(" %n*n", size)
}

AND start() = VALOF
{ LET v = VEC 15
  LET n = 0
  initstreams()
  dirs, ndirs := v, 0
  UNLESS fatmount() DO { writef("no FAT filesystem (fatresult2 %n)*n", fatresult2); RESULTIS 1 }
  writef("FAT%n, root:*n", fatinfo())
  indent := 2
  n := fatdir("", show)
  writef("%n entries*n", n)
  indent := 4
  FOR i = 0 TO ndirs - 1 DO
  { writef("%s:*n", dirs!i)
    n := fatdir(dirs!i, show)
    writef("  %n entries*n", n)
  }
  RESULTIS 0
}
