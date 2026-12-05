10 REM the interpreter's caches: names and where a false IF goes on
20 FOR I%=1 TO 6
30 IF I% MOD 2 THEN PRINT "odd ";I%; ELSE PRINT "even ";I%;
40 IF I%>3 PRINT " big";:IF I%=5 THEN PRINT " five";
50 IF I%<3 THEN PRINT " ""ELSE: not"""; ELSE IF I%=4 THEN 70 ELSE PRINT " other";
60 PRINT
70 NEXT
80 DIM A%(3):A%(2)=7:PRINT A%(2)
90 K=K+1:IF K<3 THEN CLEAR:K=5:DIM A%(5):A%(5)=K:PRINT A%(5):GOTO 90
100 B=2:C$="x":FOR J%=1 TO 3:B=B*2:C$=C$+"y":NEXT:PRINT B,C$
110 ON ERROR PRINT "Error ";ERR;" at ";ERL:END
120 A=1 B
