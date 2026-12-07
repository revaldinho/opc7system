// streams.b - standard BCPL's streams, found by name, over devices (24/11/2026; files 04/12/2026): findinput, findoutput, findupdate,
// selectinput, selectoutput, input, output, endread, endwrite, endstream. Generic: the devices are added by
// initdevices (devices.b). wrch and rdch are taken over through their globals, so the library's writef
// and the rest use the selected streams too, and programs not calling initstreams are as they were.
// A device has one stream, made by adddevice: its words are the standard scb's as far as they go, but
// scb_rdfn and scb_wrfn move one character (ch := rdfn(scb), wrfn(scb, ch)), not a buffer.
SECTION "STREAMS"
GET "libhdr"
GET "opc7sys"

STATIC { devs = 0 }

MANIFEST { dev_name = scb_endfn + 1; dev_link; dev_open; dev_upb = dev_open }

LET adddevice(name, rdfn, wrfn) BE
{ LET d = getvec(dev_upb)
  FOR i = 0 TO dev_upb DO d!i := 0
  d!scb_id   := rdfn -> (wrfn -> id_inoutscb, id_inscb), id_outscb
  d!scb_rdfn := rdfn
  d!scb_wrfn := wrfn
  d!dev_name := name
  d!dev_link := devs
  devs := d
}

// a device of files (04/12/2026: SD:): "name:path" opens path with openfn(path, write), which gives a new
// stream (its scb_endfn closes it at endstream) or 0
AND adddevopen(name, openfn) BE
{ adddevice(name, 0, 0)
  devs!scb_id := 0
  devs!dev_open := openfn
}

// a stream for "dev:path" from a device of files, or 0
AND openpath(name, write) = VALOF
{ LET d = devs
  WHILE d DO
  { LET dn = d!dev_name
    IF d!dev_open & name%0 > dn%0 DO
    { LET ok = TRUE
      FOR i = 1 TO dn%0 UNLESS capitalch(name%i) = capitalch(dn%i) DO ok := FALSE
      IF ok DO
      { LET path = VEC 64
        LET n = name%0 - dn%0
        IF n > 255 DO n := 255
        FOR i = 1 TO n DO path%i := name%(dn%0 + i)
        path%0 := n
        RESULTIS (d!dev_open)(path, write)
      }
    }
    d := d!dev_link
  }
  RESULTIS 0
}

// the device called name (either case), or 0
AND finddevice(name) = VALOF
{ LET d = devs
  WHILE d DO
  { IF samename(d!dev_name, name) RESULTIS d
    d := d!dev_link
  }
  RESULTIS 0
}

AND samename(a, b) = VALOF
{ UNLESS a%0 = b%0 RESULTIS FALSE
  FOR i = 1 TO a%0 UNLESS capitalch(a%i) = capitalch(b%i) RESULTIS FALSE
  RESULTIS TRUE
}

AND findinput(name) = VALOF
{ LET d = finddevice(name)
  UNLESS d RESULTIS openpath(name, FALSE)
  RESULTIS d!scb_rdfn -> d, 0
}

AND findoutput(name) = VALOF
{ LET d = finddevice(name)
  UNLESS d RESULTIS openpath(name, TRUE)
  RESULTIS d!scb_wrfn -> d, 0
}

AND findupdate(name) = VALOF                    // a file to read and write (07/12/2026): a device of files' only
{ IF finddevice(name) RESULTIS 0
  RESULTIS openpath(name, 2)
}

AND selectinput(scb) BE
{ UNLESS scb = 0 | scb!scb_id = id_inscb | scb!scb_id = id_inoutscb DO abort(186)
  cis := scb
}

AND selectoutput(scb) BE
{ UNLESS scb = 0 | scb!scb_id = id_outscb | scb!scb_id = id_inoutscb DO abort(187)
  cos := scb
}

AND input()  = cis
AND output() = cos

AND endstream(scb) BE            // a device's stream stays, only deselected; a file's is closed (scb_endfn)
{ IF cis = scb DO cis := 0
  IF cos = scb DO cos := 0
  IF scb & scb!scb_endfn DO (scb!scb_endfn)(scb)
}
AND endread()  BE endstream(cis)
AND endwrite() BE endstream(cos)

AND strwrch(ch) = VALOF
{ LET fn = ?
  UNLESS cos DO abort(187)
  fn := cos!scb_wrfn
  RESULTIS fn(cos, ch)
}

AND strrdch() = VALOF
{ LET fn = ?
  UNLESS cis DO abort(186)
  fn := cis!scb_rdfn
  RESULTIS fn(cis)
}

AND initstreams() BE
{ devs, cis, cos := 0, 0, 0
  initdevices()
  wrch, rdch := strwrch, strrdch
}
