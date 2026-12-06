10 REM the ? and ! memory operators (06/12/2026)
20 DIM B% 15
30 FOR I%=0 TO 15: B%?I%=I%*17: NEXT
40 PRINT B%?0, B%?1, B%?15, ?B%, ?(B%+2)
50 PRINT ~!B%, ~B%!1, ~B%!12
60 !B%=&12345678: PRINT ~B%?0, ~B%?3, ~!B%
70 B%!5=-2: PRINT B%!5, B%?5, B%?8
80 ?B%=300: PRINT ?B%
90 P%=B%+4: P%?0=65: PRINT CHR$(?P%), P%?0+1
100 X=B%: X?1=7: PRINT X?1
110 IF B%?15=255 PRINT "ok"
