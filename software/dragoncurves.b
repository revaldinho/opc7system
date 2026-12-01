// Converted from http://rosettacode.org/wiki/Dragon_curve#BBC_BASIC
//
// MODE 0
// MOVE 800,400
// REM GCOL 11
// PROCdragon(512, 12, 1)
// END
//
// DEF PROCdragon(size, split%, d)
// IF split% = 0 THEN PLOT 1, -COS(angle)*size, SIN(angle)*size
// IF split% <> 0 THEN angle = angle + d*PI/4
// IF split% <> 0 THEN PROCdragon(size/SQR(2), split%-1, 1)
// IF split% <> 0 THEN angle = angle - d*PI/2
// IF split% <> 0 THEN PROCdragon(size/SQR(2), split%-1, -1)
// IF split% <> 0 THEN angle = angle + d*PI/4
// ENDPROC
//
// OPC7system screen is 512x256
//
GET "libhdr"
GET "opc7sys"

MANIFEST {
  FIXPOINTSCALE = 1_000_000
  PI            = 3_141_593
  PIDIV4        =   785_398
  PIDIV2        = 1_570_797
  SQR2          = 1_414_214
  MAXTERMS      = 22
}

GLOBAL {
       // User globals start at ug2
       g_angle: ug2
       g_x    : ug2+1
       g_y    : ug2+2
}


LET start() = VALOF {
  LET screen, both = 0, 0
  LET timenow = ?
  g_x, g_y  := 300,100
  g_angle := 0

  initstreams()
  screen, both := findoutput("SCREEN:"), findoutput("BOTH:")
  scrclear()
  selectoutput(screen)
  timenow := sys(Sys_cputime)
  dragon ( 256*FIXPOINTSCALE,12, 1*FIXPOINTSCALE)
  scrgoto(0,30)
  selectoutput(both)
  showtimestr( sys(Sys_cputime) - timenow )
}

AND dragon( size, split, d ) BE {
  LET xnew = -muldiv(cosine(g_angle),size,FIXPOINTSCALE)
  LET ynew = muldiv(sine(g_angle),size, FIXPOINTSCALE)
  // writef ( "Dragon size: %n split: %n d: %n*n", size, split, d)
  // IF split% = 0 THEN PLOT 1, -COS(angle)*size, SIN(angle)*size
  IF split = 0 THEN {
     // Convert xnew, ynew from fixpoint system to coordinates relative to current x,y
     drawline(g_x, g_y, g_x + xnew/FIXPOINTSCALE, g_y + ynew/FIXPOINTSCALE, 1)
     g_x, g_y := g_x + xnew/FIXPOINTSCALE, g_y + ynew/FIXPOINTSCALE
  }
  IF split ~=0 THEN {
    // IF split% <> 0 THEN angle = angle + d*PI/4
    g_angle := g_angle + muldiv(d,PIDIV4,FIXPOINTSCALE)
    // IF split% <> 0 THEN PROCdragon(size/SQR(2), split%-1, 1)
    dragon( muldiv(size,FIXPOINTSCALE,SQR2), split-1, FIXPOINTSCALE)
    // IF split% <> 0 THEN angle = angle - d*PI/2
    g_angle := g_angle - muldiv(d,PIDIV2,FIXPOINTSCALE)
    // IF split% <> 0 THEN PROCdragon(size/SQR(2), split%-1, -1)
    dragon( muldiv(size,FIXPOINTSCALE,SQR2), split-1, -FIXPOINTSCALE)
    // IF split% <> 0 THEN angle = angle + d*PI/4
    g_angle := g_angle + muldiv(d,PIDIV4,FIXPOINTSCALE)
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
