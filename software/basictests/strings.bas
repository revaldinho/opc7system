10 REM strings
20 A$="Hello":B$=" world"
30 C$=A$+B$:PRINT C$;LEN(C$)
40 PRINT LEFT$(C$,3);"|";RIGHT$(C$,3);"|";MID$(C$,4);"|";MID$(C$,4,2)
50 PRINT ASC("A"), CHR$(66), ASC(""), STR$(123)+"!", STR$~255, VAL("  -42xyz"), VAL("abc")
60 PRINT STRING$(5,"ab"), INSTR("abcabc","c",4), INSTR("abc","z")
70 D$="":FOR I=1 TO 5:D$=D$+CHR$(64+I):NEXT:PRINT D$
80 E$="say ""hi""":PRINT E$, LEN E$
90 A$+="!":PRINT A$
100 N%=5:N%+=10:N%-=3:PRINT N%
110 PRINT LEFT$("abc",10), RIGHT$("abc",0)="", MID$("abc",5)=""
