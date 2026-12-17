10 A%=1:B%=2:SWAP A%,B%:PRINT A%,B%
20 A=1.5:B=-3:SWAP A,B:PRINT A,B
30 A$="x":B$="a much longer string":SWAP A$,B$:PRINT A$;"/";B$
40 A$=A$+"!":B$=B$+"yz":PRINT A$;"/";B$
50 DIM P(3),Q(5),N%(2),S$(2)
60 P(1)=5:P(2)=0.25:I%=1:SWAP P(I%),P(I%+1):PRINT P(1),P(2)
70 SWAP P(),Q():PRINT P(1),Q(1),P(5)
80 S$(0)="zero":S$(1)="one":SWAP S$(0),S$(1):PRINT S$(0),S$(1)
90 N%(2)=9:A%=4:SWAP N%(2),A%:PRINT N%(2),A%
100 A=1.5:B%=7:SWAP A,B%:PRINT A,B%
110 A=2.75:SWAP B%,A:PRINT A,B%
120 SWAP A%,A%:SWAP A$,A$:PRINT A%,A$
130 PROCa(3):PRINT G$,G%
140 IF A%=9 SWAP A,B:PRINT A,B ELSE PRINT "no"
150 END
160 DEF PROCa(X%):LOCAL L$:L$="local":G$="global":G%=8
170 SWAP L$,G$:SWAP X%,G%:PRINT L$,X%
180 ENDPROC
