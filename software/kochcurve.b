// Converted from https://rosettacode.org/wiki/Category:C
GET "libhdr"
GET "opc7sys"

MANIFEST {
  FIXPOINTSCALE = 1_000_000
  FPS           = 1_000_000
  PI            = 3_141_593
  PIDIV3        = 1_047_198
  MAXTERMS      = 22
}

LET start() = VALOF {
  LET screen, both = 0, 0
  LET x1, x2  = 10 * FPS, 500*FPS
  LET y1, y2  = 200 * FPS, 200*FPS
  LET timenow = ?

  initstreams()
  screen, both := findoutput("SCREEN:"), findoutput("BOTH:")
  scrclear()
  selectoutput(screen)
  timenow := sys(Sys_cputime)
  kochcurve ( x1, y1, x2, y2, 4 )
  scrgoto(0,30)
  selectoutput(both)
  showtimestr( sys(Sys_cputime) - timenow )
  newline()
}

AND kochcurve ( x1, y1, x2, y2, times ) BE {
  // x1,y1,x2,y2 are all kept as FIXED POINT numbers until they need to be plotted
  LET theta = PIDIV3
  
  IF times > 0 THEN {
    LET x3 = (2*x1+x2)/3
    LET y3 = (2*y1+y2)/3
    LET x5 = (2*x2+x1)/3
    LET y5 = (2*y2+y1)/3

    LET x4 = x3 + muldiv(x5 - x3,cosine(theta), FPS) + muldiv(y5 - y3, sine(theta), FPS)
    LET y4 = y3 - muldiv(x5 - x3,sine(theta), FPS) + muldiv(y5 - y3,cosine(theta), FPS)

    kochcurve(x1,y1,x3,y3,times-1)
    kochcurve(x3,y3,x4,y4,times-1)
    kochcurve(x4,y4,x5,y5,times-1)
    kochcurve(x5,y5,x2,y2,times-1)    
  }
  IF times = 0 THEN {
     drawline(x1/FPS, y1/FPS, x2/FPS, y2/FPS, 1)
  }
}

AND cosine(phi) = VALOF {
  LET sum, n, negt2, term = 0, 2, ?, FIXPOINTSCALE  // Term starts at 1 for cos
  phi := phi MOD (2*PI)
  negt2  := -muldiv(phi, phi, FIXPOINTSCALE)
  UNTIL (term=0 | n>MAXTERMS) DO  {
    sum  := sum + term
    term := muldiv( term, negt2, FIXPOINTSCALE * n * (n-1) )
    n := n+2
  }
  RESULTIS sum
}

AND sine(phi) = VALOF {
  LET sum, n, negt2, term  = 0, 3, ?, ?
  phi := phi MOD (2*PI)
  negt2  := -muldiv(phi, phi, FIXPOINTSCALE)
  term   := phi         // ie start at phi for sine (already in fixed point format)
  UNTIL (term = 0 | n>MAXTERMS) DO  {
    sum  := sum + term
    term := muldiv( term, negt2, FIXPOINTSCALE * n * (n-1))
    n := n+2
  }
  RESULTIS sum
}

AND print(num) BE {
    LET integer,decimal, sign = 0,0,""
    integer := muldiv(num,1,FIXPOINTSCALE)
    decimal := result2
    IF (integer=0 & (decimal<0)) DO {
        sign := "-"
        decimal := -decimal
    }
    writef("%s%Z .%Z6", sign, integer, decimal)
}

AND showtimestr( interval_ms ) = VALOF {
    // OPC7 timer actually accurate to 1ms so show three decimal places
    LET intp, fracp =  ?, ?
    intp := interval_ms / 1000
    fracp:= (interval_ms MOD 1000)
    writef("Runtime: %I4.%Z3 s", intp, fracp)
}
