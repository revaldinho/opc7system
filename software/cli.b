// cli.b - the OPC7 system's command line (04/12/2026, ../doc/storage.md section 5): booted from the SD card as
// CLI.BIN, at 0x2000 with its heap below 0x20000 (cli.heapstart), it reads commands from the console (the
// keyboard or the UART, CON RDCH) and runs programs from the card. A program is a .BIN file (mkbin.py)
// built for 0x20000 or above: it is loaded there, its region cleared and its checksum checked, and called
// with CLI_RUN set, so that its end returns here (opc7sys_plat.s's __plat_exit), and CLI_CWD and CLI_LINE set
// to the current directory and the command's line (05/12/2026: BASIC's files, and basic name).
//
//   dir [path], ls     the directory's entries        cd [path]      the current directory (cd .., cd /)
//   type file, cat     a file's text                  cls            clear the screen
//   mount              read the card again (after changing it)       help, quit
//   mem                the CLI's heap: words free, the largest block
//   mkdir path, md     a new directory                del path, rm   delete a file or an empty directory
//   ren from to, mv    rename, or move to another directory          copy from to, cp   copy a file
// A word in double quotes may have spaces: type "A long file name.txt" (07/12/2026).
// It sets mode 5, 80 x 50 text, where the build has it (the ULX3S's colour display; 22/12/2026), else stays in
// mode 0's 64 x 32; a program that changes the mode has the CLI's back when it ends.
//   name               run name or name.BIN, from the current directory or the root
//   fm                 the two-panel file manager (08/12/2026, fm.h)
//   recv name          a file received over the UART to the card (08/12/2026; system/sendfile.py sends it)
GET "libhdr"
GET "opc7sys"
GLOBAL { cwd: ug2; line: ug2 + 1; words: ug2 + 2; nwords: ug2 + 3; quitting: ug2 + 4
         docommand: ug2 + 5; fm: ug2 + 6; history: ug2 + 7               // (fm.h's own: ug2 + 10 on)
}

MANIFEST {
  con_out = #xFFF03                                     // the system space (opc7sys_defs.s)
  int_h = #xFFF08; n_int_h = 8                          // a program's interrupt handlers (KL SET INTERRUPT)
  gra_state = #xFFF27; n_gra_state = 6                  // the screen mode, the graphics pen, and the second
                                                        // interrupt line's vector and handler (14/12/2026)
  jv = #xFFE00; n_jv = 128                              // the jump block's vectors (KL SET VECTOR; 0xFFF40, 64, until 21/12/2026)
  env_mask = n_int_h + n_gra_state + n_jv               // savenv's vector: where the interrupt mask goes
  env_vid = env_mask + 1                                // and the display's control register
  env_int2 = env_vid + 1                                // and the second line's enable
  env_inv = env_int2 + 1                                // and whether text is inverse
  env_pen = env_inv + 1; env_paper = env_pen + 1        // and text's inks (TXT SET PEN, SET PAPER)
  txt_inv = #xFFF35                                     // (TXT SET INVERSE's, 16/12/2026)
  io_int2 = #x33
  io_vidctl = #x40
  app_lo = #x20000; app_hi = #xFE000                    // a program's words; its heap and stack above
  bin_magic = #x3743504F
  maxline = 160
  cli_mode = 5                                          // 640 x 400, 2 colours: 80 x 50 text
  rx_ack = 6; rx_nak = 21; rx_can = 24; rx_block = 1024    // recv's protocol
  rx_wait = 5000                                        // ms a byte may take before recv gives up
}

GET "edit"

// a line from the console into line, edited (edit.h: the cursor keys, a history); Esc abandons it.
// Words split at spaces into words!0...
LET readline() BE
{ LET r = 0
  line%0 := 0
  r := edline(line, maxline, history, 0)
  IF r = endstreamch DO quitting := TRUE
  IF r = 27 DO line%0 := 0
  newline()
  splitwords()
}

// line's words into words!0...: at spaces, or "a word with spaces" in double quotes
AND splitwords() BE
{ LET n = line%0
  nwords := 0
  { LET i = 1
    WHILE i <= n DO
    { LET w, k = 0, 0
      WHILE i <= n & line%i = ' ' DO i := i + 1
      IF i > n BREAK
      w := words + 21 * nwords             // up to 8 words of 80 characters
      TEST line%i = '"'
      THEN { i := i + 1                    // "a word with spaces"
             WHILE i <= n & line%i ~= '"' DO { IF k < 80 DO { k := k + 1; w%k := line%i }; i := i + 1 }
             i := i + 1
           }
      ELSE WHILE i <= n & line%i ~= ' ' DO { IF k < 80 DO { k := k + 1; w%k := line%i }; i := i + 1 }
      w%0 := k
      IF nwords < 8 DO nwords := nwords + 1
    }
  }
}

AND word(i) = i < nwords -> words + 21 * i, ""

AND same(a, b) = VALOF
{ UNLESS a%0 = b%0 RESULTIS FALSE
  FOR i = 1 TO a%0 UNLESS capitalch(a%i) = capitalch(b%i) RESULTIS FALSE
  RESULTIS TRUE
}

// the path p means from the current directory, into r (up to 255 characters): "/" or "\" at the start
// for the root; "." and ".." parts done here
AND fullpath(p, r) BE
{ LET n, i = 0, 1
  TEST p%0 > 0 & (p%1 = '/' | p%1 = '\') THEN i := 2
  ELSE FOR k = 1 TO cwd%0 DO { n := n + 1; r%n := cwd%k }
  WHILE i <= p%0 DO
  { LET s = i
    WHILE i <= p%0 & p%i ~= '/' & p%i ~= '\' DO i := i + 1
    TEST i - s = 1 & p%s = '.' THEN {}                        // .
    ELSE TEST i - s = 2 & p%s = '.' & p%(s + 1) = '.'         // ..: back a part
    THEN { WHILE n > 0 & r%n ~= '/' DO n := n - 1
           IF n > 0 DO n := n - 1
         }
    ELSE IF i > s & n < 250 DO
    { IF n > 0 DO { n := n + 1; r%n := '/' }
      FOR k = s TO i - 1 IF n < 255 DO { n := n + 1; r%n := p%k }
    }
    i := i + 1
  }
  r%0 := n
}

AND isdir(path) = VALOF
{ LET h = fatopen(path)
  LET d = h & fatsize(h) = maxint
  fatclose(h)
  RESULTIS d
}

AND failmsg(why) = why = fe_nocard -> "no SD card", why = fe_nofs -> "no FAT filesystem",
         why = fe_read -> "can't read the card", why = fe_full -> "no room", why = fe_badname -> "not a name a file can have",
         why = fe_denied -> "not allowed", why = fe_write -> "can't write the card", why = fe_nomem -> "no memory",
         why = fe_exists -> "already exists", why = fe_notempty -> "not empty", why = -1 -> "a directory", "not found"

AND fail(what) BE writef("%s: %s*n", what, failmsg(fatresult2))

// to (a full path) a directory that exists, and not from itself: from's last part added to it
AND intodir(from, to) BE IF isdir(to) & to%0 + from%0 < 250 & NOT same(from, to) DO
{ LET j = 0
  FOR i = 1 TO from%0 IF from%i = '/' DO j := i
  IF to%0 > 0 DO { to%0 := to%0 + 1; to%(to%0) := '/' }
  FOR i = j + 1 TO from%0 DO { to%0 := to%0 + 1; to%(to%0) := from%i }
}

// a file copied (full paths; to already made into a name, as intodir): 0, or why not (fe_..., -1 a
// directory), with fatresult2 set; which says which one failed: 1 from, 2 to
AND copyfile(from, to, which) = VALOF
{ LET buf = VEC 127
  LET hi, ho, n, why = 0, 0, 0, 0
  hi := fatopen(from)
  UNLESS hi DO { !which := 1; RESULTIS fatresult2 }
  IF fatsize(hi) = maxint DO { fatclose(hi); !which := 1; fatresult2 := -1; RESULTIS -1 }
  ho := fatcreate(to)
  UNLESS ho DO { why := fatresult2; fatclose(hi); !which, fatresult2 := 2, why; RESULTIS why }
  { n := fatread(hi, buf, 512)
    IF n = 0 BREAK
    UNLESS fatwrite(ho, buf, n) = n DO { why := fatresult2; BREAK }
  } REPEAT
  fatclose(hi)
  UNLESS fatclose(ho) | why DO why := fatresult2
  !which, fatresult2 := 2, why
  RESULTIS why
}

// dir: name and size, directories marked
// a FAT date and time (fatdir's written: date << 16 | time) in s as yyyy-mm-dd hh:mm (16 characters), or
// empty if there is none (31/12/2026)
AND fatdatestr(dt, s) BE
{ LET d, t = dt >> 16 & #xFFFF, dt & #xFFFF
  LET put(s, i, n, w) BE FOR k = w - 1 TO 0 BY -1 DO { s%(i + k) := '0' + n REM 10; n := n / 10 }
  s%0 := 0
  IF d = 0 RETURN
  put(s, 1, 1980 + (d >> 9), 4); s%5 := '-'; put(s, 6, d >> 5 & 15, 2); s%8 := '-'; put(s, 9, d & 31, 2)
  s%11 := ' '; put(s, 12, t >> 11, 2); s%14 := ':'; put(s, 15, t >> 5 & 63, 2)
  s%0 := 16
}

AND showent(name, attr, size, dt) BE
{ LET s = VEC 4
  writes(name)
  TEST (attr & #x10) ~= 0
  THEN { writes("/"); FOR i = name%0 + 1 TO 22 DO wrch(' '); writes("         ") }
  ELSE { FOR i = name%0 TO 22 DO wrch(' '); writef(" %i8", size) }
  fatdatestr(dt, s)
  writef("  %s*n", s)
}

AND cmd_dir() BE
{ LET p = VEC 64
  LET n = 0
  fullpath(word(1), p)
  n := fatdir(p, showent)
  TEST n < 0 THEN fail((word(1)%0 = 0 -> "/", word(1))) ELSE writef("%n %s*n", n, (n = 1 -> "entry", "entries"))
}

AND cmd_cd() BE
{ LET p = VEC 64
  fullpath((nwords > 1 -> word(1), "/"), p)
  TEST isdir(p) THEN FOR i = 0 TO p%0 DO cwd%i := p%i
  ELSE writef("%s: not a directory*n", word(1))
}

AND cmd_type() BE
{ LET p = VEC 64
  LET h, ch = 0, 0
  fullpath(word(1), p)
  h := fatopen(p)
  UNLESS h DO { fail(word(1)); RETURN }
  IF fatsize(h) = maxint DO { writef("%s: a directory*n", word(1)); fatclose(h); RETURN }
  { ch := fatrdch(h)
    IF ch = endstreamch BREAK
    UNLESS ch = '*c' DO wrch(ch)
  } REPEAT
  fatclose(h)
}

// date: the calendar clock (the ULX3S's MCP7940N, devices.b; 30/12/2026), shown, or set from
// yyyy-mm-dd hh:mm[:ss]
AND cmd_date() BE
{ LET v = VEC 6
  IF nwords > 1 DO
  { LET d, t = word(1), word(2)
    LET num(s, i, n) = VALOF
    { LET x = 0
      FOR k = i TO i + n - 1 DO { UNLESS k <= s%0 & '0' <= s%k <= '9' RESULTIS -1; x := 10 * x + s%k - '0' }
      RESULTIS x
    }
    UNLESS d%0 = 10 & d%5 = '-' & d%8 = '-' & (t%0 = 5 | t%0 = 8 & t%6 = ':') & t%3 = ':' DO
    { writes("date yyyy-mm-dd hh:mm[:ss]*n"); RETURN }
    v!0, v!1, v!2 := num(d, 1, 4), num(d, 6, 2), num(d, 9, 2)
    v!3, v!4, v!5 := num(t, 1, 2), num(t, 4, 2), t%0 = 8 -> num(t, 7, 2), 0
    UNLESS 2000 <= v!0 <= 2099 & 1 <= v!1 <= 12 & 1 <= v!2 <= 31 & 0 <= v!3 <= 23 & 0 <= v!4 <= 59 & 0 <= v!5 <= 59 DO
    { writes("date: not a date and time from 2000 to 2099*n"); RETURN }
    UNLESS rtcset(v) DO { writes("date: no calendar clock (it didn't answer)*n"); RETURN }
  }
  UNLESS rtcget(v) DO { writes("no calendar clock, or it isn't set (date yyyy-mm-dd hh:mm)*n"); RETURN }
  IF 0 <= v!6 <= 6 DO FOR i = 1 TO 3 DO wrch("SunMonTueWedThuFriSat"%(v!6 * 3 + i))
  writef(" %z2 ", v!2)
  FOR i = 1 TO 3 DO wrch("JanFebMarAprMayJunJulAugSepOctNovDec"%((v!1 - 1) * 3 + i))
  writef(" %n %z2:%z2:%z2*n", v!0, v!3, v!4, v!5)
}

AND cmd_mkdir() BE
{ LET p = VEC 64
  fullpath(word(1), p)
  UNLESS fatmkdir(p) DO fail(word(1))
}

AND cmd_del() BE
{ LET p = VEC 64
  fullpath(word(1), p)
  UNLESS fatdelete(p) DO fail(word(1))
}

// ren from to: to a directory that exists, the entry moves into it with its name
AND cmd_ren() BE
{ LET p = VEC 64
  AND q = VEC 64
  fullpath(word(1), p)
  fullpath(word(2), q)
  intodir(p, q)
  UNLESS fatrename(p, q) DO fail((fatresult2 = fe_exists | fatresult2 = fe_badname -> word(2), word(1)))
}

// copy from to: to a directory that exists, the copy goes into it with the same name
AND cmd_copy() BE
{ LET p = VEC 64
  AND q = VEC 64
  LET which = 0
  fullpath(word(1), p)
  fullpath(word(2), q)
  intodir(p, q)
  IF copyfile(p, q, @which) DO fail(word(which))
}

// recv name: a file received over the UART (08/12/2026), from system/sendfile.py. After "recv: ready",
// the sender sends "OPCS" and the length (4 bytes, low first), answered by ACK; then blocks of 1024 bytes
// (the last shorter), each followed by its CRC-32 (zlib's, low byte first). Each block is written to the
// file, then answered: ACK, or NAK (its CRC wrong: it is sent again), or CAN (stopped: a write failed, or
// too many NAKs). The last block's ACK comes after the file is closed. A byte that takes over 5 s, or Esc
// on the keyboard, stops it; a stopped file is deleted. The sender waits for each answer, so the UART's
// 64 byte FIFO never overflows while a block goes to the card.
AND crc32(v, n) = VALOF
{ LET c = -1
  FOR i = 0 TO n - 1 DO
  { c := c NEQV v%i
    FOR k = 1 TO 8 DO c := (c & 1) = 0 -> c >> 1, (c >> 1) NEQV #xEDB88320
  }
  RESULTIS NOT c
}

AND sio(ch) BE sys(Sys_ext, SIO_WRITE_CHAR, ch)

// n bytes from the UART into v%0...: FALSE if one takes over rx_wait ms, or Esc is pressed
AND rxbytes(v, n) = VALOF
{ FOR i = 0 TO n - 1 DO
  { LET t = !sys_ticks
    LET b = sys(Sys_ext, SIO_READ_CHAR)
    WHILE b < 0 DO
    { IF !sys_ticks - t > rx_wait | sys(Sys_ext, KM_TEST_ESCAPE) ~= 0 RESULTIS FALSE
      b := sys(Sys_ext, SIO_READ_CHAR)
    }
    v%i := b
  }
  RESULTIS TRUE
}

AND rxword(v, i) = v%i | v%(i + 1) << 8 | v%(i + 2) << 16 | v%(i + 3) << 24

AND cmd_recv() BE
{ LET p = VEC 64
  AND buf = VEC rx_block / 4 + 1
  LET h, len, got, n, naks, why = 0, 0, 0, 0, 0, 0
  IF nwords < 2 DO { writes("recv: a name for the file*n"); RETURN }
  fullpath(word(1), p)
  h := fatcreate(p)
  UNLESS h DO { fail(word(1)); RETURN }
  sys(Sys_ext, KM_TEST_ESCAPE, 0)                       // (an Esc from before isn't a stop)
  writes("recv: ready*n")
  TEST NOT rxbytes(buf, 8) THEN why := "nothing came"
  ELSE TEST NOT (buf%0 = 'O' & buf%1 = 'P' & buf%2 = 'C' & buf%3 = 'S') THEN why := "not sendfile.py"
  ELSE
  { len := rxword(buf, 4)
    sio(rx_ack)
    WHILE got < len DO
    { n := len - got < rx_block -> len - got, rx_block
      UNLESS rxbytes(buf, n + 4) DO { why := "stopped (a byte took too long, or Esc)"; BREAK }
      UNLESS crc32(buf, n) = rxword(buf, n) DO
      { naks := naks + 1
        IF naks > 10 DO { why := "too many bad blocks"; BREAK }
        sio(rx_nak)
        LOOP
      }
      UNLESS fatwrite(h, buf, n) = n DO { why := failmsg(fatresult2); BREAK }
      got := got + n
      IF got < len DO sio(rx_ack)
    }
  }
  TEST why
  THEN { fatclose(h); fatdelete(p); sio(rx_can); writef("recv: %s: %s*n", word(1), why) }
  ELSE TEST NOT fatclose(h)
  THEN { why := failmsg(fatresult2); fatdelete(p); sio(rx_can); writef("recv: %s: %s*n", word(1), why) }
  ELSE { sio(rx_ack); writef("recv: %s, %n bytes", word(1), len)
         IF naks DO writef(" (%n sent again)", naks)
         newline()
       }
}

// a program file: open it (name, or name.BIN; here, then in the root), check, load, run
AND findprog(name, p) = VALOF
{ LET q = VEC 64
  LET h = 0
  FOR pass = 0 TO 3 DO
  { TEST pass >= 2 THEN { q%0 := 1; q%1 := '/'; FOR k = 1 TO name%0 DO q%(k + 1) := name%k; q%0 := name%0 + 1 }
    ELSE FOR k = 0 TO name%0 DO q%k := name%k
    IF (pass & 1) = 1 DO
    { IF q%0 > 250 LOOP
      FOR k = 1 TO 4 DO q%(q%0 + k) := ".BIN"%k
      q%0 := q%0 + 4
    }
    fullpath(q, p)
    h := fatopen(p)
    IF h & fatsize(h) ~= maxint RESULTIS h
    fatclose(h)
  }
  RESULTIS 0
}

// The CLI's environment, as a program may change it: the jump block's vectors, the interrupt handlers and
// mask, the graphics pen, and the display's control register (the text cursor shown or not, the colours;
// 08/12/2026). saveenv copies it before a program runs; restoreenv puts it back after (07/12/2026),
// as the loader's g resets it, so that nothing is left pointing into the program's region, which the next
// program's load clears and overwrites. Timer 2, which a program may have left running, is stopped.
AND copywords(to, from, n) BE FOR i = 0 TO n - 1 DO to!i := from!i   // (the addresses as arguments: the SIAL
                                                                      // route can't index from a constant this large)
AND saveenv(v) BE
{ copywords(v, int_h, n_int_h)
  copywords(v + n_int_h, gra_state, n_gra_state)
  copywords(v + n_int_h + n_gra_state, jv, n_jv)
  v!env_mask := inw(io_intmask)
  v!env_vid := inw(io_vidctl) & #x7FFF                 // (bit 31 is the vertical blanking, read only)
  v!env_int2 := inw(io_int2) & 1
  v!env_inv := !txt_inv
  v!env_pen := callrom(TXT_GET_PEN); v!env_paper := callr2()
}

AND restoreenv(v) BE
{ outw(io_intmask, v!env_mask)                         // first: the program's sources masked off
  outw(io_int2, 0)                                     // and the second line
  outw(io_t2ctl, 0)                                    // timer 2 stopped, its event cleared
  outw(io_intpend, 1 << int_timer2)
  copywords(int_h, v, n_int_h)
  copywords(jv, v + n_int_h + n_gra_state, n_jv)        // (the ROM's own routines back first)
  // the screen (21/12/2026): the CLI's mode again if the program changed it (cleared, as a mode is set), else its
  // first screen shown and drawn again; then the text's inks and the pen as they were
  TEST scrgetmode() ~= v!n_int_h THEN scrsetmode(v!n_int_h) ELSE callrom(SCR_SET_SCREENS, 0, 0)
  callrom(TXT_SET_PEN, v!env_pen); callrom(TXT_SET_PAPER, v!env_paper)
  copywords(gra_state, v + n_int_h, n_gra_state)
  outw(io_vidctl, v!env_vid)                           // (0 without a display: written, ignored)
  !txt_inv := v!env_inv
  outw(io_int2, v!env_int2)
}

AND runprog(name) = VALOF
{ LET p = VEC 64
  LET hdr = VEC 7
  LET env = VEC env_paper
  LET h, load, n, entry, sum, out = 0, 0, 0, 0, 0, 0
  h := findprog(name, p)
  UNLESS h RESULTIS FALSE
  UNLESS fatread(h, hdr, 32) = 32 & hdr!0 = bin_magic & hdr!5 = 1 DO
  { writef("%s: not a program*n", p); fatclose(h); RESULTIS TRUE }
  load, n, entry := hdr!1, hdr!2, hdr!3
  UNLESS app_lo <= load & n > 0 & load + n <= app_hi & load <= entry < load + n DO
  { writef("%s: built for %x5, not for 20000 up*n", p, load); fatclose(h); RESULTIS TRUE }
  FOR a = app_lo TO app_hi - 1 BY 8 DO               // a program's memory starts as zeros (as the loader's z),
  { a!0 := 0; a!1 := 0; a!2 := 0; a!3 := 0           // 8 words a turn (07/12/2026): 2.3 cycles a word with CG, from
    a!4 := 0; a!5 := 0; a!6 := 0; a!7 := 0           // 8.0 (SIAL 7.6, from 19.3), so 26 ms for the 909K words
  }
  UNLESS fatread(h, load, 4 * n) = 4 * n DO { writef("%s: too short*n", p); fatclose(h); RESULTIS TRUE }
  fatclose(h)
  sum := hdr!4
  FOR i = 0 TO n - 1 DO sum := sum + load!i
  UNLESS sum = 0 DO { writef("%s: checksum wrong*n", p); RESULTIS TRUE }
  sys(Sys_ext, KL_FLUSH_CACHES, 3)                   // the instruction cache must see the new code
  out := !con_out
  saveenv(env)
  !cli_cwd, !cli_line := cwd, line                   // for it to see (BASIC: its files, CHAIN name)
  !cli_run := 1                                      // its end comes back here
  sys(Sys_ext, entry, 0)
  !cli_run := 0
  restoreenv(env)                                    // the vectors, handlers and pen as they were
  sys(Sys_ext, CON_SET_OUTPUT, out)                  // and the console's outputs
  RESULTIS TRUE
}

AND help() BE
{ writes("dir [path]   list a directory (ls)*n")
  writes("cd [path]    change directory (.. up, / the root)*n")
  writes("type file    show a text file (cat)*n")
  writes("cls          clear the screen*n")
  writes("mount        read the card again*n")
  writes("mem          the CLI's free memory*n")
  writes("date [yyyy-mm-dd hh:mm[:ss]]  show or set the calendar clock*n")
  writes("mkdir path   make a directory (md)*n")
  writes("del path     delete a file or an empty directory (rm)*n")
  writes("ren from to  rename, or move into a directory (mv)*n")
  writes("copy from to copy a file (cp)*n")
  writes("*"a b*"        a name with spaces, in quotes*n")
  writes("name         run name or name.BIN*n")
  writes("fm           the file manager*n")
  writes("recv name    a file from the UART (sendfile.py)*n")
  writes("quit         end the CLI*n")
}

GET "fm"

// the command in line (words): FALSE for quit
LET docommand() = VALOF
{ LET c0 = word(0)
  TEST same(c0, "dir") | same(c0, "ls") THEN cmd_dir()
  ELSE TEST same(c0, "cd") THEN cmd_cd()
  ELSE TEST same(c0, "type") | same(c0, "cat") THEN cmd_type()
  ELSE TEST same(c0, "cls") THEN sys(Sys_ext, TXT_CLEAR, 0)
  ELSE TEST same(c0, "mount") THEN { cwd%0 := 0; UNLESS fatmount() DO fail("SD:") }
  ELSE TEST same(c0, "mkdir") | same(c0, "md") THEN cmd_mkdir()
  ELSE TEST same(c0, "del") | same(c0, "rm") THEN cmd_del()
  ELSE TEST same(c0, "ren") | same(c0, "mv") THEN cmd_ren()
  ELSE TEST same(c0, "copy") | same(c0, "cp") THEN cmd_copy()
  ELSE TEST same(c0, "date") THEN cmd_date()
  ELSE TEST same(c0, "mem") THEN writef("%n words free, the largest block %n*n", heapfree(), maxvec() + 1)
  ELSE TEST same(c0, "help") THEN help()
  ELSE TEST same(c0, "fm") THEN fm()
  ELSE TEST same(c0, "recv") THEN cmd_recv()
  ELSE TEST same(c0, "quit") THEN RESULTIS FALSE
  ELSE UNLESS runprog(c0) DO writef("%s: not a command or a program*n", c0)
  RESULTIS TRUE
}

AND start() = VALOF
{ LET c = VEC 64
  AND l = VEC maxline / 4 + 1
  AND w = VEC 8 * 21
  cwd, line, words := c, l, w
  cwd%0, quitting := 0, FALSE
  history := edhistory()
  initstreams()
  scrsetmode(cli_mode)                                  // (FALSE, nothing changed, where the build hasn't it)
  writes("OPC7 CLI*n")
  UNLESS fatmount() DO fail("SD:")
  { writef("CLI /%s> ", cwd)                            // (CLI: not to be mistaken for BASIC's >, 23/12/2026)
    readline()
    IF quitting BREAK
    IF nwords = 0 LOOP
    UNLESS docommand() BREAK
  } REPEAT
  writes("bye*n")
  RESULTIS 0
}
