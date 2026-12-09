#!/usr/bin/env python3
'''
sendfile.py - send a file to the OPC7 system's SD card over the UART, through the CLI's recv command
(software/cli.b), so that programs and BASIC files needn't go by swapping the card (08/12/2026).

  sendfile.py file [name] [options]

The CLI must be at its prompt (not in a program, nor in fm). name is the card's name for the file,
from the CLI's current directory (default: file's own name; a path like games/x.bas works). The
steps: CR for a fresh prompt; "recv name"; then, after the CLI's "recv: ready", "OPCS" and the
length, and the file in blocks of 1024 bytes, each with its CRC-32. The CLI answers each block once
it is on the card (ACK; NAK: sent again; CAN: stopped, with the CLI's reason after it).

Options:
  --port P        serial port (default /dev/ttyUSB1, the Tang Nano 20K's UART)
  --baud B        default 115200
  --run           then run it: the name for a .BIN, "basic name" for a .bas; the output is shown
                  until it has been quiet for --idle seconds
  --cmd CMD       then run the CLI command CMD instead
  --terminal      with --run: an interactive terminal instead (Ctrl-] quits)
  --idle S        default 3
  --stream F      write what would be sent to F instead (every block taken as acknowledged), for
                  the simulation: sysrun.sh's STDIN=F
  --bad N         with --stream: block N (from 0) sent first with a wrong CRC, then again
'''
import sys, time, zlib, struct, os

ACK, NAK, CAN = 6, 21, 24
BLOCK = 1024


def quoted(name):
    return '"%s"' % name if ' ' in name else name


def blocks(data):
    for i in range(0, len(data), BLOCK):
        b = data[i:i + BLOCK]
        yield b + struct.pack('<I', zlib.crc32(b) & 0xFFFFFFFF)


def main():
    args = sys.argv[1:]
    opt = {'--port': '/dev/ttyUSB1', '--baud': '115200', '--idle': '3', '--stream': None, '--bad': None,
           '--cmd': None}
    flags, pos = set(), []
    while args:
        a = args.pop(0)
        if a in ('--terminal', '--run'):
            flags.add(a)
        elif a in opt:
            opt[a] = args.pop(0)
        elif a.startswith('--'):
            sys.exit('sendfile.py: unknown option %s' % a)
        else:
            pos.append(a)
    if not 1 <= len(pos) <= 2:
        sys.exit(__doc__)
    data = open(pos[0], 'rb').read()
    name = pos[1] if len(pos) == 2 else os.path.basename(pos[0])
    command = 'recv %s\r' % quoted(name)
    header = b'OPCS' + struct.pack('<I', len(data))

    if opt['--stream']:
        bad = int(opt['--bad']) if opt['--bad'] is not None else -1
        out = bytearray(command.replace('\r', '\n').encode()) + header
        for k, b in enumerate(blocks(data)):
            if k == bad:
                out += b[:-4] + bytes([b[-4] ^ 0xFF]) + b[-3:]
            out += b
        open(opt['--stream'], 'wb').write(out)
        return

    import serial
    s, pending = None, bytearray()

    def read_until(marker, secs):
        nonlocal pending
        buf, t = pending, time.time() + secs
        pending = bytearray()
        while True:
            i = buf.find(marker)
            if i >= 0:
                pending = buf[i + len(marker):]
                return bytes(buf[:i + len(marker)])
            if time.time() >= t:
                pending = buf
                return None
            buf += s.read(256)

    def answer(secs):
        '''the CLI's next protocol byte (ACK, NAK, CAN), or None'''
        nonlocal pending
        t = time.time() + secs
        while True:
            if pending:
                c = pending[0]
                pending = pending[1:]
                if c in (ACK, NAK, CAN):
                    return c
                continue
            if time.time() >= t:
                return None
            pending += s.read(64)

    for attempt in range(3):                       # a VM's USB passthrough sometimes opens a port dead
        if s:
            s.close()
        try:
            s = serial.Serial(opt['--port'], int(opt['--baud']), timeout=0.05)
        except serial.SerialException as e:
            sys.exit('sendfile.py: %s (is the board connected to this machine?)' % e)
        s.reset_input_buffer()
        pending.clear()
        s.write(b'\r')
        if read_until(b'> ', 2) is not None:
            break
    else:
        sys.exit('sendfile.py: no CLI prompt on %s' % opt['--port'])

    s.write(command.encode())
    got = read_until(b'recv: ready', 5)
    if got is None:
        reply = bytes(pending).decode(errors='replace').replace('\r', '').strip()
        sys.exit('sendfile.py: the CLI didn\'t start: %s' % (reply.splitlines()[-1] if reply else 'no answer'))
    read_until(b'\n', 1)
    t0 = time.time()
    s.write(header)
    if answer(5) != ACK:
        sys.exit('sendfile.py: no answer to the start')
    bs = list(blocks(data))
    resent = 0
    for k, b in enumerate(bs):
        while True:
            s.write(b)
            a = answer(15)
            if a == NAK:
                resent += 1
                continue
            break
        if a != ACK:
            text = (read_until(b'> ', 2) or bytes(pending)).decode(errors='replace').replace('\r', '')
            sys.exit('sendfile.py: stopped at block %d of %d: %s' % (k + 1, len(bs), text.strip().splitlines()[0]
                                                                     if text.strip() else 'no answer'))
        if sys.stderr.isatty():
            sys.stderr.write('\rsendfile.py: %d of %d bytes' % (min((k + 1) * BLOCK, len(data)), len(data)))
    if not bs and answer(5) != ACK:
        sys.exit('sendfile.py: no answer at the end')
    secs = time.time() - t0
    read_until(b'> ', 3)
    sys.stderr.write('%ssendfile.py: %s, %d bytes in %.1f s (%.1f KB/s)%s\n' %
                     ('\n' if sys.stderr.isatty() else '', name, len(data), secs, len(data) / 1024 / max(secs, 0.01),
                      ', %d blocks sent again' % resent if resent else ''))

    if '--run' not in flags and opt['--cmd'] is None:
        return
    run = opt['--cmd'] or ('basic %s' % quoted(name) if name.lower().endswith('.bas') else quoted(name))
    s.write((run + '\r').encode())
    read_until(b'\n', 2)                           # the echo
    if '--terminal' in flags:
        from serial.tools import miniterm
        term = miniterm.Miniterm(s, echo=False, eol='lf')
        term.exit_character = chr(0x1d)
        term.set_rx_encoding('utf-8')
        term.set_tx_encoding('utf-8')
        sys.stderr.write('--- running: Ctrl-] quits ---\n')
        term.start()
        term.join(True)
        return
    sys.stdout.write(bytes(pending).decode(errors='replace').replace('\r', ''))
    idle, last = float(opt['--idle']), time.time()
    while time.time() - last < idle:
        b = s.read(256)
        if b:
            sys.stdout.write(b.decode(errors='replace').replace('\r', ''))
            sys.stdout.flush()
            last = time.time()


if __name__ == '__main__':
    main()
