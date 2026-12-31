#!/usr/bin/env bash
#
# debug-bootimg.sh — adds debug output to an existing Mobile NixOS "minimal"
# boot.img (one with stage-1 SSH), without rebuilding it.
#
# Mobile NixOS starts dropbear in the initrd once the USB network is up
# (phone = 172.16.42.1). This replaces `dropbear` with a small script that
# starts a web server on port 22 instead (the only port reachable here) and
# refreshes the kernel log + display state every 3 s, also after the switch
# from the initrd to the real system:
#
#   curl http://172.16.42.1:22/report.txt
#
#   scripts/debug-bootimg.sh IN.img OUT.img ["extra kernel args" | "=full cmdline"]
#   fastboot boot OUT.img
#
set -euo pipefail
IN="$1"; OUT="$2"; EXTRA_ARGS="${3:-}"
tmp=$(mktemp -d); trap 'chmod -R u+w "$tmp" 2>/dev/null; rm -rf "$tmp"' EXIT

python3 - "$IN" "$tmp" <<'EOF'
import struct, sys
d = open(sys.argv[1], 'rb').read()
assert d[:8] == b'ANDROID!', "not an Android boot image"
ks, ka, rs, ra, ss, sa, ta, ps, hv = struct.unpack('<9I', d[8:44])
assert hv == 0, "only boot image header v0 supported"
pad = lambda n: (n + ps - 1) // ps * ps
koff = ps; roff = koff + pad(ks)
open(sys.argv[2] + '/header', 'wb').write(d[:ps])
open(sys.argv[2] + '/kernel', 'wb').write(d[koff:koff + ks])
open(sys.argv[2] + '/ramdisk.gz', 'wb').write(d[roff:roff + rs])
EOF

mkdir "$tmp/r"
( cd "$tmp/r" && zcat ../ramdisk.gz | cpio -idm --quiet --no-absolute-filenames 2>/dev/null )
eu=$(cd "$tmp/r" && ls -d nix/store/*-extra-utils* | head -1)
[[ -n "$eu" && -f "$tmp/r/$eu/bin/dropbear" ]] || { echo "no dropbear in this initrd (use a 'minimal' build)" >&2; exit 1; }
bin="$tmp/r/$eu/bin"
chmod u+w "$bin"
mv "$bin/dropbear" "$bin/dropbear.real"

cat > "$bin/dropbear" <<EOF
#!/$eu/bin/sh
# Debug hook (scripts/debug-bootimg.sh): called by Mobile NixOS instead of
#   dropbear -ERB -b /etc/banner
# The initrd disappears a few seconds later (switch to the real system), so
# busybox + its libraries are copied to /run (moved into the new root) and
# used from there. Serves on port 22 of the USB network:
#   http://172.16.42.1:22/report.txt   kernel log + display state (every 3 s)
E=/$eu
L=/run/dbg
\$E/bin/busybox mkdir -p \$L/lib \$L/www
\$E/bin/busybox cp -L \$E/bin/busybox \$L/busybox
\$E/bin/busybox cp -L \$E/lib/* \$L/lib/
bb() { \$L/lib/ld-linux-aarch64.so.1 --library-path \$L/lib \$L/busybox "\$@"; }
echo "debug hook started" > \$L/www/report.txt
bb httpd -p 22 -h \$L/www
(
  while true; do
    {
      echo "== uptime";   bb cat /proc/uptime
      echo "== root";     bb ls -la / 2>&1 | bb head -30
      echo "== cmdline";  bb cat /proc/cmdline
      echo "== drm";      bb ls -la /sys/class/drm 2>&1
      for c in /sys/class/drm/card*-*; do echo "\$c: status=\$(bb cat \$c/status 2>&1) enabled=\$(bb cat \$c/enabled 2>&1) dpms=\$(bb cat \$c/dpms 2>&1)"; done
      echo "== fb";       bb ls -la /dev/fb* /dev/dri 2>&1; bb cat /proc/fb 2>&1
      echo "== backlight"; for b in /sys/class/backlight/*; do echo "\$b: \$(bb cat \$b/brightness 2>&1)/\$(bb cat \$b/max_brightness 2>&1) bl_power=\$(bb cat \$b/bl_power 2>&1)"; done
      echo "== deferred"; bb cat /sys/kernel/debug/devices_deferred 2>&1 || { bb mount -t debugfs none /sys/kernel/debug 2>/dev/null; bb cat /sys/kernel/debug/devices_deferred 2>&1; }
      echo "== ps";       bb ps 2>&1
      echo "== dmesg";    bb dmesg 2>&1
    } > \$L/www/report.new 2>&1
    bb mv \$L/www/report.new \$L/www/report.txt
    bb sleep 3
  done
) > \$L/hook.log 2>&1 &
exit 0
EOF
chmod 755 "$bin/dropbear"

( cd "$tmp/r" && find . | sort | cpio -o -H newc -R 0:0 --quiet | gzip -9 > ../ramdisk.new.gz )

python3 - "$tmp" "$OUT" "$EXTRA_ARGS" <<'EOF'
import hashlib, struct, sys
t, out, extra = sys.argv[1], sys.argv[2], sys.argv[3]
hdr = bytearray(open(t + '/header', 'rb').read())
kernel = open(t + '/kernel', 'rb').read()
ramdisk = open(t + '/ramdisk.new.gz', 'rb').read()
ps = struct.unpack('<I', hdr[36:40])[0]
struct.pack_into('<I', hdr, 16, len(ramdisk))
if extra.startswith('='):
    cmd = extra[1:].encode()          # "=ARGS" replaces the whole command line
elif extra:
    cmd = hdr[64:576].split(b'\0')[0] + b' ' + extra.encode()
else:
    cmd = None
if cmd is not None:
    assert len(cmd) < 512, "cmdline too long"
    hdr[64:576] = cmd.ljust(512, b'\0')
sha = hashlib.sha1()
for blob in (kernel, ramdisk, b''):
    sha.update(blob); sha.update(struct.pack('<I', len(blob)))
hdr[576:608] = sha.digest().ljust(32, b'\0')
pad = lambda b: b + b'\0' * ((-len(b)) % ps)
open(out, 'wb').write(pad(bytes(hdr)) + pad(kernel) + pad(ramdisk))
print(f"wrote {out}: kernel {len(kernel)}, ramdisk {len(ramdisk)}")
EOF
