// sdread.b - the ROM's SD pack from BCPL (03/12/2026, ../doc/storage.md step 2): SD INIT and SD STATUS
// through sys(Sys_ext, slot), SD READ BLOCK through callrom(slot, block, address), its blocks as
// 128 words with buf%i byte i. Reads the partition table and the FAT boot sector, prints the card's
// kind, the partition and the volume label, then reads the partition's first 256 blocks (128 KB),
// prints their sum (which depends on the image) and the speed (which depends on the clock).
GET "libhdr"
GET "opc7sys"

LET rd32(buf, i) = buf%i | buf%(i+1)<<8 | buf%(i+2)<<16 | buf%(i+3)<<24

LET start() = VALOF
{ LET buf = VEC 127
  LET st, first, sum, t = 0, 0, 0, 0
  initstreams()
  writes("sdread*n")
  st := sys(Sys_ext, SD_INIT)
  IF st = 0 DO { writef("no card: %x3*n", callr2()); RESULTIS 1 }
  UNLESS sys(Sys_ext, SD_STATUS) = st DO { writes("SD STATUS isn't SD INIT's*n"); RESULTIS 1 }
  writef("card ready, %s, version %n*n", (st & 2) ~= 0 -> "SDHC", "SDSC", (st & 4) ~= 0 -> 2, 1)
  UNLESS callrom(SD_READ_BLOCK, 0, buf) = 1 DO { writef("block 0: error %x3*n", callr2()); RESULTIS 1 }
  UNLESS buf%510 = #x55 & buf%511 = #xAA DO { writes("block 0: no partition table*n"); RESULTIS 1 }
  first := rd32(buf, 454)
  writef("partition 1: type %x2, blocks %n from %n*n", buf%450, rd32(buf, 458), first)
  UNLESS callrom(SD_READ_BLOCK, first, buf) = 1 DO { writef("boot sector: error %x3*n", callr2()); RESULTIS 1 }
  writes("label ")
  st := (buf%22 | buf%23) = 0 -> 71, 43       // the label's place: FAT32's, or FAT16's
  FOR i = 0 TO 10 DO wrch(buf%(st + i))
  newline()
  t := sys(Sys_cputime)
  FOR b = first TO first + 255 DO
  { UNLESS callrom(SD_READ_BLOCK, b, buf) = 1 DO { writef("block %n: error %x3*n", b, callr2()); RESULTIS 1 }
    FOR i = 0 TO 127 DO sum := sum + buf!i
  }
  t := sys(Sys_cputime) - t
  writef("256 blocks: sum %x8*n", sum)
  writef("in %n ms, %n KB/s*n", t, t = 0 -> 0, 128000 / t)
  RESULTIS 0
}
