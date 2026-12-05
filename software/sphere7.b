// sphere7 - an adaptation of the BBC Sphere program for the opc7 system
//
// OPC screen is 512x256
//
GET "libhdr"
GET "opc7sys"

MANIFEST {  
  FIXPOINTSCALE = 1_000_000
  PI            = 3_141_593
  MAXTERMS      = 22
}

LET start() = VALOF {
  LET screen, both = 0, 0
  LET x,y = ?,?
  LET xold, yold  = 256,128
  LET xoffset, yoffset = 256, 128
  LET xscale, yscale = 128,110   // dont scale Y to quite touch top and bottom
  LET timenow = ?

  initstreams()
  screen, both := findoutput("SCREEN:"), findoutput("BOTH:") 
  scrclear()
  selectoutput(screen)

  timenow := sys(Sys_cputime)
  FOR phi= 0 TO 126_000_000 BY 0_250_000 DO {
      x := muldiv(sine(phi), xscale, FIXPOINTSCALE) + xoffset
      y := muldiv(muldiv(cosine(phi), sine(muldiv(phi,0_950_000, FIXPOINTSCALE)), FIXPOINTSCALE),yscale,FIXPOINTSCALE) + yoffset
      drawline(xold, yold, x, y, 1)
      xold := x
      yold := y
    }
  scrgoto(0,30)
  selectoutput(both)
  showtimestr( sys(Sys_cputime) - timenow )
  newline()
}  

AND cosine(phi) = VALOF {
  LET sum, n, negt2, term = 0, 2, ?, FIXPOINTSCALE  // Term starts at 1 for cos
  IF phi >= (2*PI) DO phi := phi MOD (2*PI)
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
  IF phi >= (2*PI) DO phi := phi MOD (2*PI)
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













    
