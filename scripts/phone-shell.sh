#!/usr/bin/env python3
#
# Root shell on the phone running the "minimal" debug image
# (busybox telnetd on 172.16.42.1:23, USB network only).
#
#   scripts/phone-shell.sh                 # interactive
#   scripts/phone-shell.sh 'dmesg | tail'  # run one command, print output
#
import os, select, socket, sys, time

HOST, PORT = os.environ.get("PHONE_IP", "172.16.42.1"), 23

def strip_telnet(data, sock):
    # Refuse every telnet option negotiation, return payload bytes.
    out = bytearray(); i = 0
    while i < len(data):
        b = data[i]
        if b == 255 and i + 2 < len(data) and data[i+1] in (251, 252, 253, 254):
            cmd, opt = data[i+1], data[i+2]
            reply = 254 if cmd in (251, 252) else 252  # DONT / WONT
            if cmd in (251, 253):
                sock.sendall(bytes([255, reply, opt]))
            i += 3
        else:
            out.append(b); i += 1
    return bytes(out)

s = socket.create_connection((HOST, PORT), timeout=10)
s.setblocking(False)

def read_for(sec):
    buf = b""; end = time.time() + sec
    while time.time() < end:
        r, _, _ = select.select([s], [], [], 0.2)
        if r:
            d = s.recv(65536)
            if not d: break
            buf += strip_telnet(d, s); end = time.time() + 1.0
    return buf

if len(sys.argv) > 1:
    read_for(1.0)
    marker = "__END_OF_CMD__"
    s.sendall((" ".join(sys.argv[1:]) + f"; echo {marker}\n").encode())
    out = b""; end = time.time() + 120
    while marker.encode() + b"\r\n" not in out and marker.encode() + b"\n" not in out and time.time() < end:
        out += read_for(1.0)
    text = out.decode(errors="replace").replace("\r", "")
    lines = text.split("\n")[1:]  # drop echoed command
    print("\n".join(l for l in lines if marker not in l))
else:
    import termios, tty
    old = termios.tcgetattr(sys.stdin)
    try:
        tty.setraw(sys.stdin)
        while True:
            r, _, _ = select.select([s, sys.stdin], [], [])
            if s in r:
                d = s.recv(65536)
                if not d: break
                os.write(sys.stdout.fileno(), strip_telnet(d, s))
            if sys.stdin in r:
                d = os.read(sys.stdin.fileno(), 1024)
                if d == b"\x1d": break  # Ctrl-]
                s.sendall(d)
    finally:
        termios.tcsetattr(sys.stdin, termios.TCSADRAIN, old)
