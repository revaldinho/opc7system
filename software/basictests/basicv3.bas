10 REM BASIC V: MID$, LEFT$ and RIGHT$ assignment, RETURN parameters, LOCAL arrays, whole arrays
20 A$="hello world"
30 MID$(A$,7)="WORLD!!":PRINT A$
40 MID$(A$,1,2)="HEY":PRINT A$
50 LEFT$(A$)="J":PRINT A$
60 LEFT$(A$,3)="abcdef":PRINT A$
70 RIGHT$(A$)="xyz":PRINT A$
80 RIGHT$(A$,2)="12345":PRINT A$
90 MID$(A$,20)="no":PRINT A$
100 B$="":MID$(B$,1)="x":PRINT "[";B$;"]"
110 X%=1:Y=2.5:Z$="in":PROCr(X%,Y,Z$):PRINT X%;" ";Y;" ";Z$
120 PROCr(N%,M,S$):PRINT N%;" ";M;" ";S$
130 DIM Q%(3):Q%(2)=7:PROCr(Q%(2),Y,Z$):PRINT Q%(2)
140 K%=5:PROCsame(K%):PRINT K%
150 PRINT FNf(I%);" ";I%
160 DIM D$(3):D$()="a","b","c","d":PRINT D$(0);D$(1);D$(2);D$(3)
170 D$()="z":PRINT D$(0);D$(3)
180 D$()="p","q":PRINT D$(0);D$(1);D$(2)
190 DIM E(1,2):E()=1,2,3,4,5,6:PRINT E(0,0);E(0,2);E(1,0);E(1,2)
200 DIM F(1,2):F()=E():PRINT F(1,1)
210 DIM G%(3):G%()=9:PRINT G%(0)+G%(3)
220 PROCloc:PROCloc:PRINT
230 DIM L$(1):L$(1)="outer":PROCloc:PRINT L$(1)
240 PRINT FNdepth(3)
250 END
260 DEF PROCr(RETURN a%,RETURN b,RETURN c$):a%=a%+10:b=b*2:c$=c$+"out":ENDPROC
270 DEF PROCsame(RETURN K%):K%=K%*3:ENDPROC
280 DEF FNf(RETURN n%):n%=42:=n%+1
290 DEF PROCloc:LOCAL L$():DIM L$(2):L$(1)="inner":PRINT L$(1);" ";:ENDPROC
300 DEF FNdepth(n%):LOCAL w%():DIM w%(n%):w%(0)=n%:IF n%=0 THEN =0
310 =w%(0)+FNdepth(n%-1)
