// sdtype.b - prints an SD card file (04/12/2026, ../doc/storage.md step 3): its path is read from the UART,
// a line (sdtype.stdin in simulation), then the file is copied to the UART through findinput("SD:path"),
// followed by its size in bytes.
GET "libhdr"
GET "opc7sys"

LET start() = VALOF
{ LET name = VEC 64
  LET n, ch, s = 3, 0, 0
  initstreams()
  writes("path: ")
  name%1, name%2, name%3 := 'S', 'D', ':'
  { ch := rdch()
    IF ch = '*n' | ch = '*c' | ch = endstreamch BREAK
    IF n < 255 DO { n := n + 1; name%n := ch }
  } REPEAT
  name%0 := n
  newline()
  s := findinput(name)
  UNLESS s DO { writef("%s: not found (fatresult2 %n)*n", name, fatresult2); RESULTIS 1 }
  selectinput(s)
  n := 0
  { ch := rdch()
    IF ch = endstreamch BREAK
    wrch(ch)
    n := n + 1
  } REPEAT
  endread()
  selectinput(findinput("UART:"))
  writef("*n%n bytes*n", n)
  RESULTIS 0
}
