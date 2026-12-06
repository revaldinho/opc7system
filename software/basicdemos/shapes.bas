10 REM shapes.bas - OPC7 BASIC graphics demo (05/12/2026)
20 MODE 0
30 REM a fan of lines from the bottom left
40 FOR I%=0 TO 1279 STEP 64
50 MOVE 0,0: DRAW I%,1023
60 NEXT
70 REM filled triangles, inverted where they overlap
80 GCOL 3,1
90 FOR I%=0 TO 4
100 MOVE 700+I%*100,100: MOVE 900+I%*60,100: PLOT 85,800+I%*80,600
110 NEXT
120 REM a chequerboard of rectangles
130 GCOL 0,1
140 FOR Y%=0 TO 3: FOR X%=0 TO 3
150 IF (X%+Y%) MOD 2=0 THEN MOVE 700+X%*120,650+Y%*90: PLOT 101,800+X%*120,720+Y%*90
160 NEXT: NEXT
170 REM a circle of points about the middle (each a small rotation of the last)
180 VDU 29,640;512;
190 X%=0: Y%=300
200 FOR A%=1 TO 120
210 X%=X%-Y%*52 DIV 1000: Y%=Y%+X%*52 DIV 1000
220 PLOT 69,X%,Y%
230 NEXT
240 VDU 26
250 PRINT TAB(0,0)"OPC7 BASIC graphics"
