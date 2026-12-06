10 REM BASIC V: nesting, loops through the caches, reals, PROC/FN
20 FOR I%=1 TO 3
30   CASE I% OF
40     WHEN 1
50       CASE I%*10 OF
60         WHEN 10:PRINT "inner ten"
70         OTHERWISE PRINT "inner other"
80       ENDCASE
90       PRINT "after inner"
100     WHEN 2
110       J%=0:WHILE J%<I%:PRINT "j";J%;:J%+=1:ENDWHILE:PRINT
120     OTHERWISE
130       IF I%=3 THEN
140         CASE "x" OF
150           WHEN "y":PRINT "no"
160           WHEN "x":PRINT "x matched"
170         ENDCASE
180       ENDIF
190   ENDCASE
200 NEXT
210 X=1.5
220 CASE X OF
230   WHEN 1:PRINT "int one"
240   WHEN 1.5:PRINT "one and a half"
250 ENDCASE
260 N%=0:T%=0
270 WHILE N%<1000:T%+=N%:N%+=1:ENDWHILE
280 PRINT T%
290 PRINT FNfirst(7)
300 PROCcount(3)
310 K%=0
320 REPEAT
330   IF K% MOD 2=0 THEN
340     PRINT "even ";K%
350   ELSE
360     PRINT "odd ";K%
370   ENDIF
380   K%+=1
390 UNTIL K%=4
400 IF 1 THEN PRINT "single" ELSE PRINT "no"
410 IF 0 THEN PRINT "no" ELSE PRINT "single else"
420 END
430 DEFFNfirst(n)
440 LOCAL i%
450 i%=1
460 WHILE TRUE
470   IF i%*i%>n THEN =i%
480   i%+=1
490 ENDWHILE
500 DEFPROCcount(n)
510 LOCAL i%
520 WHILE n>0
530   i%=n:WHILE i%>0:PRINT "*";:i%-=1:ENDWHILE:PRINT
540   PROCcount(n-1):n=0
550 ENDWHILE
560 ENDPROC
