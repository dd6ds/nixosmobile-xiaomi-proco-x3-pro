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
#   KERNEL_FROM=other/boot.img ...   use the kernel of another build with this initrd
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
import os
kimg = os.environ.get('KERNEL_FROM')   # take kernel (+ appended DTB) from another boot.img
if kimg:
    k = open(kimg, 'rb').read()
    kks = struct.unpack('<I', k[8:12])[0]; kps = struct.unpack('<I', k[36:40])[0]
    open(sys.argv[2] + '/kernel', 'wb').write(k[kps:kps + kks])
else:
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
cd \$L   # the real system may mount a fresh /run over this one: keep using it via the cwd
bb() { ./lib/ld-linux-aarch64.so.1 --library-path ./lib ./busybox "\$@"; }
echo "debug hook started" > www/report.txt
bb httpd -p 22 -h \$L/www
(
  bb mkdir -p p
  while true; do
    # After the switch to the real system our root is still the old initrd:
    # look at the real system through our own /proc and /proc/1/root.
    [ -e p/1 ] || bb mount -t proc proc p
    R=p/1/root
    {
      echo "== uptime";   bb cat p/uptime
      echo "== system";   bb ls -la \$R/run/current-system 2>&1 | bb head -3
      echo "== cmdline";  bb cat p/cmdline
      echo "== drm";      bb ls -la \$R/sys/class/drm 2>&1
      for c in \$R/sys/class/drm/card*-*; do echo "\$c: status=\$(bb cat \$c/status 2>&1) enabled=\$(bb cat \$c/enabled 2>&1) dpms=\$(bb cat \$c/dpms 2>&1)"; done
      echo "== fb";       bb ls -la \$R/dev/fb* \$R/dev/dri 2>&1; bb cat p/fb 2>&1
      echo "== backlight"; for b in \$R/sys/class/backlight/*; do echo "\$b: \$(bb cat \$b/brightness 2>&1)/\$(bb cat \$b/max_brightness 2>&1) bl_power=\$(bb cat \$b/bl_power 2>&1)"; done
      echo "== modules";  bb cat p/modules 2>&1 | bb cut -d' ' -f1 | bb tr '\n' ' '; echo
      echo "== modprobe path"; bb cat p/sys/kernel/modprobe 2>&1
      SW=/run/current-system/sw/bin
      if [ ! -e www/modcheck.txt ] && [ -L \$R/run/booted-system ] && [ \$(bb cut -d. -f1 p/uptime) -gt 40 ]; then
        bb chroot \$R \$SW/env PATH=\$SW \$SW/sh -c '
          set -x
          uname -r
          cat /proc/sys/kernel/modules_disabled
          readlink -f /run/booted-system/kernel /run/booted-system/kernel-modules
          M=/run/booted-system/kernel-modules/lib/modules/\$(uname -r)
          ls -la \$M
          wc -l \$M/modules.dep \$M/modules.alias \$M/modules.builtin
          grep -i nt36672 \$M/modules.builtin \$M/modules.dep \$M/modules.alias | head
          find -L \$M -iname "*nt36672*" -o -iname "qrtr*"
          modprobe --show-depends panel-tianma-nt36672
          modprobe -v -v panel-tianma-nt36672; echo "modprobe exit=\$?"
          ko=\$(find -L \$M -iname "panel-tianma-nt36672*" | head -1); [ -n "\$ko" ] && { insmod \$ko; echo "insmod exit=\$?"; }
          cat /proc/modules
          ls /sys/class/drm
        ' > www/modcheck.txt 2>&1
      fi
      echo "== modcheck"; bb cat www/modcheck.txt
      echo "== modprobe.log"; bb cat www/modprobe.log 2>&1
      echo "== failed units"; bb chroot \$R /run/current-system/sw/bin/systemctl --failed --no-pager 2>&1 | bb head -30
      echo "== ps";       bb ps 2>&1 | bb head -80
      echo "== phosh";    bb chroot \$R /run/current-system/sw/bin/systemctl status phosh display-manager --no-pager -l 2>&1 | bb head -60
      echo "== journal phosh/phoc"; bb chroot \$R /run/current-system/sw/bin/journalctl -b --no-pager -o short-monotonic -u phosh -u display-manager 2>&1 | bb tail -150
      echo "== journal grep"; bb chroot \$R /run/current-system/sw/bin/journalctl -b --no-pager -o short-monotonic 2>&1 | bb grep -iE "phoc|phosh|wlr|egl|mesa|gbm|freedreno|msm|drm|gmu|zap|a6xx|adreno|firmware" | bb tail -150
      echo "== journal";  bb chroot \$R /run/current-system/sw/bin/journalctl -b --no-pager -o short-monotonic 2>&1 | bb tail -300
      echo "== dmesg";    bb dmesg 2>&1
    } > www/report.new 2>&1
    bb mv www/report.new www/report.txt
    bb sleep 5
  done
) > hook.log 2>&1 &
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
struct.pack_into('<I', hdr, 8, len(kernel))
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
