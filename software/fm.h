// fm.h - the CLI's file manager, fm (08/12/2026): two panels of directory entries on the text screen, in
// the style of Norton Commander. GET by cli.b, whose path, command and program code it uses. Its size is the
// mode's (22/12/2026): C columns by R rows, 64 x 32 in mode 0 and 80 x 50 in the CLI's mode 5; each panel C / 2
// columns, the entries' names all but 9 of them:
//   row 0       each panel's directory (the active one's inverted)
//   rows 1-R-6  its entries, directories first, then by name: * marked, the selected one inverted
//   row R-5     a line
//   row R-4     the selected entry's whole name and size, and the directory's counts (or the marked ones')
//   row R-3     messages and questions
//   row R-2     the command line: what is typed goes there, and Enter runs it as a CLI command
//   row R-1     the function keys
//
// Every key has a Ctrl one too, for a keyboard without function keys or a page and arrow keys (the MAX
// II, or a terminal on the UART):
//   Up Down PgUp PgDn Home End   ^P ^N ^B ^F ^A ^E    move the selection
//   Tab                          ^I                   the other panel
//   Enter                        ^M                   the command typed; or open a directory, run a .BIN,
//                                                     BASIC with a .BAS or .BBC, view anything else
//   Right / Left                 ^O / ^U              into a directory / up one (Backspace too, when
//                                                     nothing is typed)
//   Insert                       ^T                   mark or unmark, then down (Copy, Move and Delete
//                                                     act on the marked ones, else the selected one)
//   F1                           ? (nothing typed)    help
//   F2                           ^G                   the selected name into the command line
//   F3                           ^V                   view a file
//   F5, F6                       ^C, ^R               copy, move (or rename): to the other panel's
//                                                     directory, which can be changed first
//   F7                           ^K                   make a directory
//   F8, Delete                   ^D                   delete
//   F10                          ^Q                   back to the CLI (in the active panel's directory)
//                                ^L                   draw it all again
//   Esc                                               clear the command line; no, at a question
MANIFEST {
  fm_maxent = 1000; fm_poolw = 12000                    // a panel's entries, and words for them
  // a panel: its directory (a string, the CLI's form: "" the root, "a/b"), then
  pn_n = 65; pn_top = 66; pn_sel = 67; pn_ents = 68; pn_pool = 69; pn_used = 70; pn_files = 71
  pn_dirs = 72; pn_marks = 73; pn_mbytes = 74; pn_size = 75
  // an entry: its attributes, size and mark, then its name (a string)
  en_attr = 0; en_size = 1; en_mark = 2; en_date = 3; en_name = 4
  // the keyboard's keys without ASCII (KM: the PS/2 keyboard)
  k_up = #x80; k_down = #x81; k_left = #x82; k_right = #x83; k_home = #x84; k_end = #x85
  k_pgup = #x86; k_pgdn = #x87; k_ins = #x88; k_f1 = #x91; k_f2 = #x92; k_f3 = #x93; k_f5 = #x95
  k_f6 = #x96; k_f7 = #x97; k_f8 = #x98; k_f10 = #x9A; k_del = #x89
  fm_cmdmax = 160
}
GLOBAL { fmp: ug2 + 10; fmact: ug2 + 11; fmcur: ug2 + 12; fmcmd: ug2 + 13; fmbuf: ug2 + 14; fmmsg: ug2 + 15
         fmdone: ug2 + 16; fmerr: ug2 + 17
         fm_cols: ug2 + 18; fm_trows: ug2 + 19                // the screen's text columns and rows (C, R)
         fm_rows: ug2 + 20; fm_w: ug2 + 21; fm_nw: ug2 + 22 } // entry rows (1 to R-6), a panel's columns, a name's

// ---------------------------------------------------------------- drawing
// s in w columns from (col, row): cut, or padded with spaces
LET fm_str(s, col, row, w) BE FOR i = 1 TO w DO scrdraw((i <= s%0 -> s%i, ' '), col + i - 1, row)

AND fm_inv(col, row, w) BE fillrect(col * 8, row * 8, w * 8, 8, 2)

// fmbuf, a line being made: fm_clr empties it, fm_put adds a string, fm_putn a number
AND fm_clr() BE fmbuf%0 := 0
AND fm_put(s) BE FOR i = 1 TO s%0 IF fmbuf%0 < 255 DO { fmbuf%0 := fmbuf%0 + 1; fmbuf%(fmbuf%0) := s%i }
AND fm_putch(ch) BE IF fmbuf%0 < 255 DO { fmbuf%0 := fmbuf%0 + 1; fmbuf%(fmbuf%0) := ch }
AND fm_putn(n) BE { IF n > 9 DO fm_putn(n / 10); fm_putch('0' + n REM 10) }

AND fm_isdir(e) = (e!en_attr & #x10) ~= 0

AND fm_isdots(e) = (e + en_name)%0 = 2 & (e + en_name)%1 = '.' & (e + en_name)%2 = '.'

// panel pn's entry i in row r
AND fm_entry(pn, i, r) BE
{ LET p = fmp!pn
  LET x = pn * (fm_cols / 2)
  LET e, s = 0, 0
  IF i >= p!pn_n DO { fm_str("", x, r, fm_w); RETURN }
  e := (p!pn_ents)!i
  s := e + en_name
  scrdraw((e!en_mark -> '**', ' '), x, r)
  TEST s%0 < fm_nw THEN fm_str(s, x + 1, r, fm_nw)
  ELSE { FOR k = 1 TO fm_nw - 2 DO scrdraw(s%k, x + k, r); scrdraw('~', x + fm_nw - 1, r); scrdraw(' ', x + fm_nw, r) }
  TEST fm_isdir(e) THEN fm_str("   <DIR>", x + fm_nw + 1, r, 8)
  ELSE { LET l = 0
         fm_clr(); fm_putn(e!en_size); l := fmbuf%0
         FOR k = 1 TO 8 DO { LET d = k - 8 + l
                              scrdraw((d >= 1 -> fmbuf%d, ' '), x + fm_nw + k, r)
                            }
       }
  IF pn = fmact & i = p!pn_sel DO fm_inv(x, r, fm_w)
}

// panel pn: its directory and entries
AND fm_panel(pn) BE
{ LET p = fmp!pn
  LET x = pn * (fm_cols / 2)
  fm_clr(); fm_putch('/')
  TEST p%0 <= fm_w - 1 THEN fm_put(p)
  ELSE { fm_put("..."); FOR k = p%0 - fm_w + 5 TO p%0 DO fm_putch(p%k) }
  fm_str(fmbuf, x, 0, fm_w)
  IF pn = fmact DO fillrect(x * 8, 0, fm_w * 8, 7, 2)   // (its last pixel row not: apart from a bar below)
  FOR r = 1 TO fm_rows DO fm_entry(pn, p!pn_top + r - 1, r)
}

// row R-4: the selected entry, or the marked ones; the counts
AND fm_info() BE
{ LET p = fmp!fmact
  fm_clr()
  TEST p!pn_marks > 0
  THEN { fm_putn(p!pn_marks); fm_put(" marked, "); fm_putn(p!pn_mbytes); fm_put(" bytes") }
  ELSE IF p!pn_sel < p!pn_n DO
  { LET e = (p!pn_ents)!(p!pn_sel)
    LET s = e + en_name
    LET d = VEC 4
    LET t = VEC 10
    LET w = 0                                          // the name's room: what the size and date leave
    fatdatestr(e!en_date, d)
    fm_clr()
    TEST fm_isdir(e) THEN fm_put("<DIR>") ELSE { fm_putn(e!en_size); fm_put(" bytes") }
    IF d%0 > 0 DO { fm_put("  "); fm_put(d) }
    FOR k = 0 TO fmbuf%0 DO t%k := fmbuf%k
    w := fm_cols - 22 - fmbuf%0 - 1
    IF w < 12 DO w := 12
    fm_clr()
    FOR k = 1 TO (s%0 <= w -> s%0, w) DO fm_putch(s%k)
    IF s%0 > w DO fm_putch('~')
    fm_putch(' ')
    fm_put(t)
  }
  WHILE fmbuf%0 < fm_cols - 20 DO fm_putch(' ')
  fm_putn(p!pn_files); fm_put((p!pn_files = 1 -> " file ", " files ")); fm_putn(p!pn_dirs)
  fm_put((p!pn_dirs = 1 -> " dir", " dirs"))
  fm_str(fmbuf, 0, fm_trows - 4, fm_cols)
}

// why the last FAT call failed, for name, kept in fmerr to show (fm_say(fmerr, "")) after the panels
// are loaded again (which overwrites the entries' names)
AND fm_err(name) BE
{ LET why = fatresult2
  fm_clr(); fm_put(name); fm_put(": "); fm_put(failmsg(why))
  FOR k = 0 TO fmbuf%0 DO fmerr%k := fmbuf%k
}

// row R-3: a message (until the next key)
AND fm_say(a, b) BE
{ fm_clr(); fm_put(a); fm_put(b)
  fm_str(fmbuf, 0, fm_trows - 3, fm_cols)
  fmmsg := TRUE
}

// row R-2: the command line, and the text cursor at its end
AND fm_cmdline() BE
{ LET n = fmcmd%0
  LET f = n > fm_cols - 3 -> n - fm_cols + 4, 1        // its end, if it is long
  fm_clr(); fm_put("> ")
  FOR k = f TO n DO fm_putch(fmcmd%k)
  fm_str(fmbuf, 0, fm_trows - 2, fm_cols)
  scrgoto(fmbuf%0, fm_trows - 2)
}

// a function key's number and its label, inverted with a space before it (the font's letters start in
// a cell's first column): from column x, the next one's column
AND fm_fkey(n, s, x) = VALOF
{ fm_str(n, x, fm_trows - 1, n%0)
  fm_str(s, x + n%0 + 1, fm_trows - 1, s%0); fm_inv(x + n%0, fm_trows - 1, s%0 + 1)
  RESULTIS x + n%0 + s%0 + 2
}

AND fm_keys() BE
{ LET x = 0
  fm_str("", 0, fm_trows - 1, fm_cols)
  x := fm_fkey("1", "Help", x); x := fm_fkey("2", "Name", x); x := fm_fkey("3", "View", x)
  x := fm_fkey("5", "Copy", x); x := fm_fkey("6", "Move", x); x := fm_fkey("7", "Mkdir", x)
  x := fm_fkey("8", "Del", x); x := fm_fkey("10", "Quit", x)
  fm_str("? help", fm_cols - 6, fm_trows - 1, 6)
}

AND fm_draw() BE
{ sys(Sys_ext, TXT_CLEAR, 0)
  drawline((fm_w * 8) + 3, 0, (fm_w * 8) + 3, (fm_trows - 5) * 8 + 3, TRUE)
  drawline(0, (fm_trows - 5) * 8 + 3, fm_cols * 8 - 1, (fm_trows - 5) * 8 + 3, TRUE)
  fm_panel(0); fm_panel(1); fm_info(); fm_keys()
  fmmsg := FALSE
  fm_cmdline()
}

// ---------------------------------------------------------------- the panels' entries
AND fm_add(name, attr, size, dt) BE
{ LET p = fmcur
  LET w = en_name + name%0 / 4 + 1
  LET e = 0
  IF p!pn_n >= fm_maxent | p!pn_used + w > fm_poolw RETURN
  e := p!pn_pool + p!pn_used
  p!pn_used := p!pn_used + w
  e!en_attr, e!en_size, e!en_mark, e!en_date := attr, size, FALSE, dt
  FOR k = 0 TO name%0 DO (e + en_name)%k := name%k
  (p!pn_ents)!(p!pn_n) := e
  p!pn_n := p!pn_n + 1
  TEST (attr & #x10) ~= 0 THEN p!pn_dirs := p!pn_dirs + 1 ELSE p!pn_files := p!pn_files + 1
}

// a before b: directories first, then by name (either case)
AND fm_before(a, b) = VALOF
{ LET s, t = a + en_name, b + en_name
  UNLESS fm_isdir(a) = fm_isdir(b) RESULTIS fm_isdir(a)
  FOR i = 1 TO (s%0 < t%0 -> s%0, t%0) DO
  { LET c, d = capitalch(s%i), capitalch(t%i)
    UNLESS c = d RESULTIS c < d
  }
  RESULTIS s%0 < t%0
}

// panel p's entries again from its directory (the root if it has gone), sorted; the selection on the
// entry called keep if there is one, else where it was
AND fm_load(p, keep) BE
{ LET v, n, f = p!pn_ents, 0, 0
  fmcur := p
  p!pn_n, p!pn_used, p!pn_files, p!pn_dirs, p!pn_marks, p!pn_mbytes := 0, 0, 0, 0, 0, 0
  IF p%0 > 0 DO fm_add("..", #x10, 0)
  f := p!pn_n
  IF fatdir(p, fm_add) < 0 & p%0 > 0 DO
  { p%0 := 0; p!pn_n, p!pn_used, p!pn_files, p!pn_dirs := 0, 0, 0, 0; f := 0
    fatdir(p, fm_add)
  }
  IF p%0 > 0 DO p!pn_dirs := p!pn_dirs - 1            // (.. isn't counted)
  n := p!pn_n
  { LET gap = (n - f) / 2                               // a Shell sort, after the ..
    WHILE gap > 0 DO
    { FOR i = f + gap TO n - 1 DO
      { LET e, j = v!i, i
        WHILE j - gap >= f & fm_before(e, v!(j - gap)) DO { v!j := v!(j - gap); j := j - gap }
        v!j := e
      }
      gap := gap / 2
    }
  }
  IF keep DO FOR i = 0 TO n - 1 IF same(keep, v!i + en_name) DO { p!pn_sel := i; BREAK }
  IF p!pn_sel >= n DO p!pn_sel := n - 1
  IF p!pn_sel < 0 DO p!pn_sel := 0
  fm_show(p)
}

// the selection in view: the panel's first row moved if need be
AND fm_show(p) BE
{ IF p!pn_sel < p!pn_top DO p!pn_top := p!pn_sel
  IF p!pn_sel >= p!pn_top + fm_rows DO p!pn_top := p!pn_sel - fm_rows + 1
  IF p!pn_top > 0 & p!pn_top > p!pn_n - fm_rows DO p!pn_top := p!pn_n - fm_rows
  IF p!pn_top < 0 DO p!pn_top := 0
}

AND fm_sel() = VALOF
{ LET p = fmp!fmact
  RESULTIS p!pn_sel < p!pn_n -> (p!pn_ents)!(p!pn_sel), 0
}

// the CLI's directory is the active panel's
AND fm_setcwd() BE { LET p = fmp!fmact; FOR i = 0 TO p%0 DO cwd%i := p%i }

AND fm_reload() BE
{ fm_load(fmp!0, 0); fm_load(fmp!1, 0)
  fm_setcwd()
}

// into the directory name (from the active panel: .. up, with the one left selected)
AND fm_enter(name) BE
{ LET p = fmp!fmact
  LET q = VEC 64
  AND keep = VEC 64
  keep%0 := 0
  IF name%0 = 2 & name%1 = '.' & name%2 = '.' DO
  { LET j = 0
    IF p%0 = 0 RETURN
    FOR i = 1 TO p%0 IF p%i = '/' DO j := i
    FOR i = j + 1 TO p%0 DO { keep%0 := keep%0 + 1; keep%(keep%0) := p%i }
  }
  fullpath(name, q)
  UNLESS isdir(q) DO { fm_say(name, ": not a directory"); RETURN }
  FOR i = 0 TO q%0 DO p%i := q%i
  p!pn_sel, p!pn_top := 0, 0
  fm_load(p, (keep%0 > 0 -> keep, 0))
  fm_setcwd()
  fm_panel(fmact); fm_info()
}

// ---------------------------------------------------------------- the keyboard and questions
AND fm_key() = VALOF
{ LET ch = rdch()
  IF ch = endstreamch DO fmdone := TRUE
  IF fmmsg DO { fm_str("", 0, fm_trows - 3, fm_cols); fmmsg := FALSE }
  RESULTIS ch
}

// a line edited in row R-3 after the prompt, starting as s (s changed): TRUE at Enter, FALSE at Esc
AND fm_ask(prompt, s) = VALOF
{ LET ch = 0
  { LET n = s%0
    LET w = fm_cols - 1 - prompt%0
    fm_clr(); fm_put(prompt)
    FOR k = (n > w -> n - w + 1, 1) TO n DO fm_putch(s%k)
    fm_str(fmbuf, 0, fm_trows - 3, fm_cols)
    scrgoto(fmbuf%0, fm_trows - 3)
    ch := fm_key()
    IF fmdone | ch = 27 | ch = 17 DO { fm_str("", 0, fm_trows - 3, fm_cols); fm_cmdline(); RESULTIS FALSE }
    IF ch = 13 | ch = 10 BREAK
    TEST (ch = 8 | ch = 127) THEN { IF n > 0 DO s%0 := n - 1 }
    ELSE IF 32 <= ch < 127 & n < 250 DO { s%0 := n + 1; s%(n + 1) := ch }
  } REPEAT
  fm_str("", 0, fm_trows - 3, fm_cols)
  fm_cmdline()
  RESULTIS TRUE
}

// a yes or no
AND fm_yes(a, b) = VALOF
{ LET ch = 0
  fm_say(a, b)
  scrgoto(fmbuf%0, fm_trows - 3)
  ch := fm_key()
  fm_cmdline()
  RESULTIS ch = 'y' | ch = 'Y'
}

AND fm_wait() BE
{ writes("*nPress a key")
  rdch()
  newline()
}

// ---------------------------------------------------------------- the actions
// the entries acted on: the marked ones, else the selected one (not ..): how many, the first in !first
AND fm_targets(first) = VALOF
{ LET p = fmp!fmact
  LET e = fm_sel()
  IF p!pn_marks > 0 DO
  { FOR i = 0 TO p!pn_n - 1 IF ((p!pn_ents)!i)!en_mark DO { !first := (p!pn_ents)!i; BREAK }
    RESULTIS p!pn_marks
  }
  IF e = 0 | fm_isdots(e) RESULTIS 0
  !first := e
  RESULTIS 1
}

AND fm_mark() BE
{ LET p = fmp!fmact
  LET e = fm_sel()
  IF e & NOT fm_isdots(e) DO
  { e!en_mark := NOT e!en_mark
    TEST e!en_mark THEN { p!pn_marks := p!pn_marks + 1; p!pn_mbytes := p!pn_mbytes + (fm_isdir(e) -> 0, e!en_size) }
    ELSE { p!pn_marks := p!pn_marks - 1; p!pn_mbytes := p!pn_mbytes - (fm_isdir(e) -> 0, e!en_size) }
  }
  IF p!pn_sel < p!pn_n - 1 DO p!pn_sel := p!pn_sel + 1
}

// copy (move FALSE) or move the targets: to the other panel's directory, or where the question says
AND fm_copy(move) BE
{ LET p = fmp!fmact
  LET o = fmp!(1 - fmact)
  LET dest = VEC 64
  AND from = VEC 64
  AND to = VEC 64
  AND q = VEC 64
  LET first, n, which = 0, 0, 0
  n := fm_targets(@first)
  IF n = 0 RETURN
  fm_clr(); fm_put((move -> "Move ", "Copy "))
  TEST n = 1 THEN fm_put(first + en_name) ELSE { fm_putn(n); fm_put(" entries") }
  fm_put(" to: ")
  FOR k = 0 TO fmbuf%0 DO q%k := fmbuf%k
  dest%0 := 1; dest%1 := '/'
  FOR k = 1 TO o%0 DO { dest%0 := dest%0 + 1; dest%(dest%0) := o%k }
  UNLESS fm_ask(q, dest) RETURN
  FOR i = 0 TO p!pn_n - 1 DO
  { LET e = (p!pn_ents)!i
    UNLESS p!pn_marks > 0 -> e!en_mark, e = first LOOP
    fullpath(e + en_name, from)
    fullpath(dest, to)
    intodir(from, to)
    TEST move
    THEN UNLESS fatrename(from, to) DO { fm_err(e + en_name); fm_reload(); fm_draw(); fm_say(fmerr, ""); RETURN }
    ELSE IF copyfile(from, to, @which) DO
    { fm_err((which = 1 -> e + en_name, dest)); fm_reload(); fm_draw(); fm_say(fmerr, ""); RETURN }
  }
  fm_reload(); fm_draw()
}

AND fm_delete() BE
{ LET p = fmp!fmact
  LET path = VEC 64
  AND q = VEC 64
  LET first, n = 0, 0
  n := fm_targets(@first)
  IF n = 0 RETURN
  fm_clr(); fm_put("Delete ")
  TEST n = 1 THEN fm_put(first + en_name) ELSE { fm_putn(n); fm_put(" entries") }
  fm_put("? (Y/N) ")
  FOR k = 0 TO fmbuf%0 DO q%k := fmbuf%k
  UNLESS fm_yes(q, "") DO { fm_str("", 0, fm_trows - 3, fm_cols); RETURN }
  FOR i = 0 TO p!pn_n - 1 DO
  { LET e = (p!pn_ents)!i
    UNLESS p!pn_marks > 0 -> e!en_mark, e = first LOOP
    fullpath(e + en_name, path)
    UNLESS fatdelete(path) DO { fm_err(e + en_name); fm_reload(); fm_draw(); fm_say(fmerr, ""); RETURN }
  }
  fm_reload(); fm_draw()
}

AND fm_mkdir() BE
{ LET name = VEC 64
  AND path = VEC 64
  name%0 := 0
  UNLESS fm_ask("Make directory: ", name) & name%0 > 0 RETURN
  fullpath(name, path)
  UNLESS fatmkdir(path) DO { fm_err(name); fm_say(fmerr, ""); RETURN }
  fm_load(fmp!fmact, name); fm_load(fmp!(1 - fmact), 0); fm_draw()
}

// a file's text, a screen at a time
AND fm_view(e) BE
{ LET path = VEC 64
  LET h, ch, col, row = 0, 0, 0, 0
  fullpath(e + en_name, path)
  h := fatopen(path)
  UNLESS h DO { fm_err(e + en_name); fm_say(fmerr, ""); RETURN }
  scrcursor(FALSE)
  sys(Sys_ext, TXT_CLEAR, 0)
  { ch := fatrdch(h)
    IF ch = endstreamch BREAK
    IF ch = '*c' LOOP
    TEST ch = '*n' THEN col := fm_cols
    ELSE TEST ch = '*t' THEN col := (col + 8) & -8
    ELSE { scrdraw(ch, col, row); col := col + 1 }
    IF col >= fm_cols DO { col := 0; row := row + 1 }
    IF row = fm_trows - 1 DO
    { fm_str("-- more: a key, Esc back", 0, row, fm_cols); fm_inv(0, row, 24)
      ch := rdch()
      IF ch = 27 | ch = 17 | ch = endstreamch BREAK
      sys(Sys_ext, TXT_CLEAR, 0)
      row := 0
    }
  } REPEAT
  IF ch = endstreamch DO
  { fm_str("-- the end: a key", 0, fm_trows - 1, fm_cols); fm_inv(0, fm_trows - 1, 17)
    rdch()
  }
  fatclose(h)
  scrcursor(TRUE)
  fm_draw()
}

// the command line as a CLI command, with the screen the console's until a key
AND fm_run() BE
{ FOR k = 0 TO fmcmd%0 DO line%k := fmcmd%k
  fmcmd%0 := 0
  splitwords()
  IF nwords = 0 DO { fm_cmdline(); RETURN }
  sys(Sys_ext, TXT_CLEAR, 0)
  writef("CLI /%s> %s*n", cwd, line)             // (as the CLI's prompt)
  sys(Sys_ext, KM_TEST_ESCAPE, 0)                      // (an Esc pressed here isn't the program's)
  TEST same(word(0), "fm") THEN {}
  ELSE TEST NOT docommand() THEN fmdone := TRUE
  ELSE fm_wait()
  // cd changes the active panel's directory
  { LET p = fmp!fmact
    UNLESS same(p, cwd) DO { FOR i = 0 TO cwd%0 DO p%i := cwd%i; p!pn_sel, p!pn_top := 0, 0 }
  }
  UNLESS fmdone DO { fm_reload(); fm_draw() }
}

// Enter on an entry: a directory opened, a program run, BASIC with a .BAS or .BBC, others viewed
AND fm_open(e) BE
{ LET s = e + en_name
  LET ext = VEC 1
  ext%0 := 0
  IF fm_isdir(e) DO { fm_enter(s); RETURN }
  IF s%0 > 4 & s%(s%0 - 3) = '.' DO { ext%0 := 3; FOR k = 1 TO 3 DO ext%k := s%(s%0 - 3 + k) }
  TEST same(ext, "BIN") | same(ext, "BAS") | same(ext, "BBC")
  THEN { fm_clr()
         UNLESS same(ext, "BIN") DO fm_put("basic ")
         TEST fm_hasspace(s) THEN { fm_putch('"'); fm_put(s); fm_putch('"') } ELSE fm_put(s)
         FOR k = 0 TO fmbuf%0 DO fmcmd%k := fmbuf%k
         fm_run()
       }
  ELSE fm_view(e)
}

AND fm_hasspace(s) = VALOF
{ FOR i = 1 TO s%0 IF s%i = ' ' RESULTIS TRUE
  RESULTIS FALSE
}

// the selected name into the command line, for a program's arguments (BASIC's before a .BAS or .BBC)
AND fm_name() BE
{ LET e = fm_sel()
  LET s = 0
  UNLESS e & NOT fm_isdots(e) RETURN
  s := e + en_name
  IF fmcmd%0 > 0 & fmcmd%(fmcmd%0) ~= ' ' DO fm_cmdch(' ')
  IF fmcmd%0 = 0 & s%0 > 4 & s%(s%0 - 3) = '.' & capitalch(s%(s%0 - 2)) = 'B' &
     (capitalch(s%(s%0 - 1)) = 'A' & capitalch(s%(s%0)) = 'S' |
      capitalch(s%(s%0 - 1)) = 'B' & capitalch(s%(s%0)) = 'C') DO FOR k = 1 TO 6 DO fm_cmdch("basic "%k)
  IF fm_hasspace(s) DO fm_cmdch('"')
  FOR k = 1 TO s%0 DO fm_cmdch(s%k)
  IF fm_hasspace(s) DO fm_cmdch('"')
  fm_cmdch(' ')
  fm_cmdline()
}

AND fm_cmdch(ch) BE IF fmcmd%0 < fm_cmdmax DO { fmcmd%0 := fmcmd%0 + 1; fmcmd%(fmcmd%0) := ch }

AND fm_help() BE
{ sys(Sys_ext, TXT_CLEAR, 0)
  writes("fm, the file manager: keys (^ is Ctrl)*n*n")
  writes("Up Down PgUp PgDn Home End  ^P ^N ^B ^F ^A ^E  move*n")
  writes("Tab                         ^I     the other panel*n")
  writes("Enter                       ^M     run what is typed; else open a*n")
  writes("                                   directory, run a .BIN, BASIC a*n")
  writes("                                   .BAS or .BBC, view anything else*n")
  writes("Right                       ^O     into a directory*n")
  writes("Left, Backspace             ^U     up a directory*n")
  writes("Insert                      ^T     mark or unmark: Copy, Move and*n")
  writes("                                   Delete act on the marked ones*n")
  writes("F1                          ?      this help (with nothing typed)*n")
  writes("F2                          ^G     the name into the command line*n")
  writes("F3                          ^V     view a file*n")
  writes("F5                          ^C     copy to the other panel's directory*n")
  writes("F6                          ^R     move or rename*n")
  writes("F7                          ^K     make a directory*n")
  writes("F8, Delete                  ^D     delete*n")
  writes("F10                         ^Q     back to the CLI*n")
  writes("                            ^L     draw the screen again*n")
  writes("Esc                                clear the command line; at a*n")
  writes("                                   question, cancel*n*n")
  writes("Anything typed goes to the command line: Enter runs it as a CLI*n")
  writes("command, in the active panel's directory.*n")
  fm_wait()
  fm_draw()
}

// ---------------------------------------------------------------- fm
LET fm() BE
{ LET c = VEC fm_cmdmax / 4 + 1
  AND b = VEC 64
  AND pv = VEC 1
  AND m = VEC 64
  AND mi = VEC 2
  LET ch = 0
  fmp, fmcmd, fmbuf, fmerr := pv, c, b, m
  fmcmd%0, fmact, fmdone, fmmsg := 0, 0, FALSE, FALSE
  // the size from the mode (8 x 8 cells): 64 x 32 if it can't be had
  fm_cols, fm_trows := txt_w, txt_h
  IF scrmodeinfo(scrgetmode(), mi) DO fm_cols, fm_trows := mi!0 / 8, mi!1 / 8
  fm_rows, fm_w := fm_trows - 6, fm_cols / 2 - 1
  fm_nw := fm_w - 9
  FOR i = 0 TO 1 DO
  { LET p = getvec(pn_size)
    LET v, w = getvec(fm_maxent), getvec(fm_poolw)
    UNLESS p & v & w DO
    { freevec(p); freevec(v); freevec(w)
      IF i = 1 DO { freevec((fmp!0)!pn_ents); freevec((fmp!0)!pn_pool); freevec(fmp!0) }
      writes("fm: no memory*n")
      RETURN
    }
    FOR k = 0 TO cwd%0 DO p%k := cwd%k
    p!pn_ents, p!pn_pool, p!pn_sel, p!pn_top := v, w, 0, 0
    fmp!i := p
  }
  fm_load(fmp!0, 0); fm_load(fmp!1, 0)
  scrcursor(TRUE)
  fm_draw()
  UNTIL fmdone DO
  { LET p = fmp!fmact
    LET e = 0
    LET sel = p!pn_sel
    ch := fm_key()
    IF fmdone BREAK
    e := fm_sel()
    SWITCHON ch INTO
    { DEFAULT:
        IF 32 <= ch < 127 DO
        { IF ch = '?' & fmcmd%0 = 0 DO { fm_help(); ENDCASE }
          fm_cmdch(ch); fm_cmdline()
        }
        ENDCASE
      CASE k_up: CASE 16: p!pn_sel := p!pn_sel - 1; ENDCASE
      CASE k_down: CASE 14: p!pn_sel := p!pn_sel + 1; ENDCASE
      CASE k_pgup: CASE 2: p!pn_sel := p!pn_sel - fm_rows; ENDCASE
      CASE k_pgdn: CASE 6: p!pn_sel := p!pn_sel + fm_rows; ENDCASE
      CASE k_home: CASE 1: p!pn_sel := 0; ENDCASE
      CASE k_end: CASE 5: p!pn_sel := p!pn_n - 1; ENDCASE
      CASE 9: fmact := 1 - fmact; fm_setcwd(); fm_panel(0); fm_panel(1); fm_info(); ENDCASE
      CASE 13: CASE 10:
        TEST fmcmd%0 > 0 THEN fm_run() ELSE IF e DO fm_open(e)
        ENDCASE
      CASE k_right: CASE 15: IF e & fm_isdir(e) DO fm_enter(e + en_name); ENDCASE
      CASE 8: CASE 127:
        IF fmcmd%0 > 0 DO { fmcmd%0 := fmcmd%0 - 1; fm_cmdline(); ENDCASE }
      CASE k_left: CASE 21: fm_enter(".."); ENDCASE
      CASE k_ins: CASE 20: fm_mark(); fm_show(p); fm_panel(fmact); fm_info(); ENDCASE
      CASE k_f1: fm_help(); ENDCASE
      CASE k_f2: CASE 7: fm_name(); ENDCASE
      CASE k_f3: CASE 22: IF e & NOT fm_isdir(e) DO fm_view(e); ENDCASE
      CASE k_f5: CASE 3: fm_copy(FALSE); ENDCASE
      CASE k_f6: CASE 18: fm_copy(TRUE); ENDCASE
      CASE k_f7: CASE 11: fm_mkdir(); ENDCASE
      CASE k_f8: CASE k_del: CASE 4: fm_delete(); ENDCASE
      CASE k_f10: CASE 17: fmdone := TRUE; ENDCASE
      CASE 12: fm_draw(); ENDCASE
      CASE 27: fmcmd%0 := 0; fm_cmdline(); ENDCASE
    }
    // the selection moved: kept to the entries, and the panel drawn again if it is still showing
    IF fmp!fmact = p & p!pn_sel ~= sel DO
    { LET top = p!pn_top
      IF p!pn_sel >= p!pn_n DO p!pn_sel := p!pn_n - 1
      IF p!pn_sel < 0 DO p!pn_sel := 0
      fm_show(p)
      TEST p!pn_top = top
      THEN { fm_entry(fmact, sel, sel - top + 1); fm_entry(fmact, p!pn_sel, p!pn_sel - top + 1) }
      ELSE fm_panel(fmact)
      fm_info()
      fm_cmdline()
    }
  }
  FOR i = 0 TO 1 DO { freevec((fmp!i)!pn_ents); freevec((fmp!i)!pn_pool); freevec(fmp!i) }
  sys(Sys_ext, TXT_CLEAR, 0)
  scrcursor(TRUE)
}
