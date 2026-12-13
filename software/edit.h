// edit.h - the line editor shared by the CLI and BASIC (10/12/2026): edline(buf, max, hist, keyfn)
// edits a line in buf from the console (rdch, echoed with wrch), hist a history from edhistory() (or 0,
// none), keyfn (or 0) given the control keys it doesn't use (BASIC's Ctrl-O, page mode; 13/12/2026).
// Keys (^ is Ctrl: every key has one, for the MAX keyboard and serial terminals, which send the arrows
// as Esc sequences):
//
//   Left  Right       ^B ^F   back or forward a character
//   Home  End         ^A ^E   to the line's start or end
//   Backspace         ^H      delete the character before the cursor (DEL, 127, too: terminals send it)
//   Delete            ^D      delete the character at the cursor
//                     ^K      delete from the cursor to the end
//                     ^U      clear the line
//   Up    Down        ^P ^N   the lines entered before (history), older and newer
//                     ^O      (BASIC, through keyfn) page mode on or off
//   Enter                     take the line
//
// Typing inserts at the cursor. The cursor goes back with BS (8), which on the screen goes back over a
// wrapped row (TXT OUTPUT, 10/12/2026); a serial terminal's may not, so there a line longer than the
// terminal is wide can look wrong while being edited (the line itself is right).
// GET it after libhdr.

MANIFEST {
  ed_up = #x80; ed_down = #x81; ed_left = #x82; ed_right = #x83; ed_home = #x84; ed_end = #x85
  ed_del = #x89                    // the Delete key (KM)
  ed_hn = 8                        // lines kept
  ed_hw = 64                       // words a line takes (up to 255 characters)
}

// a history: h!0 the lines kept, h!1 the newest's slot; the slots from h + 2, ed_hw words each, ed_hn
// of them and one more for the line being edited while an older one is shown. 0 if there's no room
LET edhistory() = VALOF
{ LET h = getvec(2 + (ed_hn + 1) * ed_hw)
  IF h DO h!0, h!1 := 0, 0
  RESULTIS h
}

AND ed_slot(h, i) = h + 2 + i * ed_hw

// copy string s into d, up to max characters
AND ed_copy(s, d, max) BE
{ LET n = s%0 < max -> s%0, max
  FOR i = 1 TO n DO d%i := s%i
  d%0 := n
}

// the screen's cursor at q, before character q + 1: show characters q + 1 to n, then blank spaces (over
// what was there), and put the cursor back at p
AND ed_show(buf, q, n, blank, p) BE
{ FOR i = q + 1 TO n DO wrch(buf%i)
  FOR i = 1 TO blank DO wrch(' ')
  FOR i = p + 1 TO n + blank DO wrch(8)
}

// edit buf (a string; its text, if any, is shown first, to edit) up to max characters, with the history
// hist (0: none); keyfn(ch) (0: none) for a control key not used here. The result: 0 Enter, buf the line; endstreamch the input's end, or 27 Esc (buf as
// typed). The caller writes the newline.
AND edline(buf, max, hist, keyfn) = VALOF
{ LET n, p, h = buf%0, buf%0, 0          // length, cursor (the characters before it), history step
  IF n > max DO n, p := max, max
  ed_show(buf, 0, n, 0, n)
  { LET ch = rdch()
    IF ch = endstreamch | ch = 27 DO { buf%0 := n; RESULTIS ch }
    SWITCHON ch INTO
    { DEFAULT:
        IF ch < 32 & keyfn ~= 0 DO keyfn(ch)
        IF (32 <= ch < 127 | 160 <= ch <= 255) & n < max DO
        { FOR i = n TO p + 1 BY -1 DO buf%(i + 1) := buf%i
          n, p := n + 1, p + 1
          buf%p := ch
          ed_show(buf, p - 1, n, 0, p)
        }
        LOOP
      CASE '*n': CASE '*c':
        buf%0 := n
        IF hist ~= 0 & n > 0 DO                 // into the history, unless the newest is the same
        { LET k, s = hist!0, hist!1
          UNLESS k > 0 & ed_same(buf, ed_slot(hist, s)) DO
          { s := k = 0 -> 0, (s + 1) REM ed_hn
            ed_copy(buf, ed_slot(hist, s), 255)
            hist!1 := s
            IF k < ed_hn DO hist!0 := k + 1
          }
        }
        RESULTIS 0
      CASE ed_left: CASE 2:
        IF p > 0 DO { p := p - 1; wrch(8) }
        LOOP
      CASE ed_right: CASE 6:
        IF p < n DO { p := p + 1; wrch(buf%p) }
        LOOP
      CASE ed_home: CASE 1:
        FOR i = 1 TO p DO wrch(8)
        p := 0
        LOOP
      CASE ed_end: CASE 5:
        ed_show(buf, p, n, 0, n)
        p := n
        LOOP
      CASE 8: CASE 127:
        IF p > 0 DO
        { FOR i = p TO n - 1 DO buf%i := buf%(i + 1)
          n, p := n - 1, p - 1
          wrch(8)
          ed_show(buf, p, n, 1, p)
        }
        LOOP
      CASE ed_del: CASE 4:
        IF p < n DO
        { FOR i = p + 1 TO n - 1 DO buf%i := buf%(i + 1)
          n := n - 1
          ed_show(buf, p, n, 1, p)
        }
        LOOP
      CASE 11:
        ed_show(buf, p, p, n - p, p)
        n := p
        LOOP
      CASE 21:
        FOR i = 1 TO p DO wrch(8)
        ed_show(buf, 0, 0, n, 0)
        n, p := 0, 0
        LOOP
      CASE ed_up: CASE 16:
        IF hist ~= 0 & h < hist!0 DO
        { IF h = 0 DO { buf%0 := n; ed_copy(buf, ed_slot(hist, ed_hn), 255) }
          h := h + 1
          n := ed_load(buf, max, ed_slot(hist, (hist!1 - h + 1 + ed_hn) REM ed_hn), n, p)
          p := n
        }
        LOOP
      CASE ed_down: CASE 14:
        IF hist ~= 0 & h > 0 DO
        { h := h - 1
          n := ed_load(buf, max, ed_slot(hist, h = 0 -> ed_hn, (hist!1 - h + 1 + ed_hn) REM ed_hn), n, p)
          p := n
        }
        LOOP
    }
  } REPEAT
}

// show s in place of the line being edited (n characters, the cursor at p), the cursor at its end: its length
AND ed_load(buf, max, s, n, p) = VALOF
{ LET m = 0
  FOR i = 1 TO p DO wrch(8)
  ed_copy(s, buf, max)
  m := buf%0
  ed_show(buf, 0, m, n > m -> n - m, 0, m)
  RESULTIS m
}

AND ed_same(a, b) = VALOF
{ UNLESS a%0 = b%0 RESULTIS FALSE
  FOR i = 1 TO a%0 UNLESS a%i = b%i RESULTIS FALSE
  RESULTIS TRUE
}
