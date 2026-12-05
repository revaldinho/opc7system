10 REM procedures and functions
20 PROChello
30 PROCsay("abc", 3)
40 PRINT FNsq(7), FNfact(10), FNfib(15)
50 A=5:B$="outer":PROCloc:PRINT A;" ";B$
60 PRINT FNrev("Hello world")
70 PRINT FNmax(3,9), FNmax(-2,-8)
80 I%=99:PROCcount:PRINT I%
90 PROChanoi(3,1,3,2)
100 PRINT FNgcd(1071,462)
110 X=10:PRINT FNaddx(5)
120 PRINT EVAL("2+3*4"), EVAL("FNsq(5)")
130 PROCnested(3)
140 END
200 DEF PROChello:PRINT "hello":ENDPROC
210 DEF PROCsay(s$,n%)
220 LOCAL i%
230 FOR i%=1 TO n%:PRINT s$;:NEXT:PRINT
240 ENDPROC
250 DEF FNsq(x)=x*x
260 DEF FNfact(n):IF n<=1 THEN =1 ELSE =n*FNfact(n-1)
270 DEF FNfib(n):IF n<2 THEN =n
280 =FNfib(n-1)+FNfib(n-2)
290 DEF PROCloc:LOCAL A,B$:A=1:B$="inner":PRINT A;" ";B$:ENDPROC
300 DEF FNrev(s$):LOCAL r$,i%:FOR i%=LEN s$ TO 1 STEP -1:r$=r$+MID$(s$,i%,1):NEXT:=r$
310 DEF FNmax(a,b):IF a>b THEN =a ELSE =b
320 DEF PROCcount:LOCAL I%:FOR I%=1 TO 3:PRINT I%;:NEXT:PRINT:ENDPROC
330 DEF PROChanoi(n,f,t,v):IF n=0 THEN ENDPROC
340 PROChanoi(n-1,f,v,t):PRINT "move ";n;" from ";f;" to ";t:PROChanoi(n-1,v,t,f):ENDPROC
350 DEF FNgcd(a,b):IF b=0 THEN =a ELSE =FNgcd(b,a MOD b)
360 DEF FNaddx(y)=x+y
370 DEF PROCnested(d):IF d=0 THEN ENDPROC
380 PRINT "depth ";d:REPEAT:PROCnested(d-1):UNTIL TRUE:ENDPROC
