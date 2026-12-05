10 REM sieve of Eratosthenes
20 N%=2000
30 DIM F%(N%)
40 C%=0
50 FOR I%=2 TO N%
60 IF F%(I%)=0 THEN C%=C%+1:IF I%*I%<=N% THEN FOR J%=I%*I% TO N% STEP I%:F%(J%)=1:NEXT
70 NEXT
80 PRINT C%;" primes up to ";N%
90 FOR I%=1990 TO 2000:IF F%(I%)=0 PRINT I%
100 NEXT
