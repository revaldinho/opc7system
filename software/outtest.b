// outtest.b - the output devices (04/12/2026): a line to each of CON:, UART:, SCREEN: and BOTH:. Run by
// the CLI (cli.sdfiles), where CON: is the UART and the screen: each line must appear once on each
// output it names (the screen: the frame); BOTH: had put each character on the screen twice.
GET "libhdr"
GET "opc7sys"

LET line(dev) BE
{ LET o = output()
  selectoutput(findoutput(dev))
  writef("to %s*n", dev)
  selectoutput(o)
}

LET start() = VALOF
{ initstreams()
  line("CON:"); line("UART:"); line("SCREEN:"); line("BOTH:")
  RESULTIS 0
}
