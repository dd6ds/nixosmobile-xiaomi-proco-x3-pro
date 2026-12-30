#
# Variant "minimal": no GUI, verbose boot, debug access over USB.
# Use it to bring up / debug the port.
#
# On the computer (USB network, the phone is 172.16.42.1):
#   ip addr add 172.16.42.2/24 dev <usb-iface>
#   curl http://172.16.42.1/dmesg.txt     # kernel log, refreshed every 3 s
#   curl http://172.16.42.1/info.txt      # display / drm / deferred devices
#   scripts/phone-shell.sh                # root shell via telnet (port 23)
#   ssh root@172.16.42.1                  # dropbear with config/authorized_keys
#
# WARNING: web logs and the telnet shell need no password. They only listen on
# the USB network and only exist in this debug variant.
#
{ config, lib, pkgs, ... }:

let
  collector = pkgs.writeText "debug-collect.sh" ''
    mkdir -p /debug-www
    while true; do
      dmesg > /debug-www/dmesg.txt.new 2>&1
      mv /debug-www/dmesg.txt.new /debug-www/dmesg.txt
      {
        echo "== uname";      uname -a
        echo "== cmdline";    cat /proc/cmdline
        echo "== uptime";     cat /proc/uptime
        echo "== drm";        ls -la /sys/class/drm 2>&1
        echo "== fb";         ls -la /dev/fb* 2>&1; cat /proc/fb 2>&1
        echo "== backlight";  for b in /sys/class/backlight/*; do echo "$b: $(cat $b/brightness 2>&1)/$(cat $b/max_brightness 2>&1) power=$(cat $b/bl_power 2>&1)"; done
        echo "== deferred";   mount -t debugfs none /sys/kernel/debug 2>/dev/null; cat /sys/kernel/debug/devices_deferred 2>&1
        echo "== ps";         ps 2>&1
        echo "== mounts";     cat /proc/mounts
        echo "== stage-1 log"; cat /run/log/* /var/log/* 2>/dev/null | tail -200
      } > /debug-www/info.txt.new 2>&1
      mv /debug-www/info.txt.new /debug-www/info.txt
      sleep 3
    done
  '';
in
{
  mobile.beautification = {
    silentBoot = false;
    splash = false;
  };

  boot.kernelParams = [ "ignore_loglevel" ];

  mobile.boot.stage-1 = {
    usb.enable = true;
    networking.enable = true;
    ssh.enable = true;
    contents = [
      { object = ./authorized_keys; symlink = "/root/.ssh/authorized_keys"; }
      { object = collector; symlink = "/debug-collect.sh"; }
      # glibc looks for NSS modules in its own store path; without this,
      # dropbear cannot resolve the user "root" and refuses every login.
      { object = "${pkgs.glibc.out}/lib/libnss_files.so.2"; symlink = "/lib/libnss_files.so.2"; }
    ];
    tasks = [
      (pkgs.writeText "debug-access-task.rb" ''
        # Debug access on the USB network (minimal variant only):
        # logs over http (port 80) and a root shell over telnet (port 23).
        class Tasks::DebugAccess < SingletonTask
          def initialize()
            add_dependency(:Target, :Networking)
            Targets[:SwitchRoot].add_dependency(:Task, self)
          end

          def run()
            FileUtils.mkdir_p("/debug-www")
            System.spawn("sh", "/debug-collect.sh")
            System.spawn("busybox", "httpd", "-p", "80", "-h", "/debug-www")
            FileUtils.mkdir_p("/dev/pts")
            System.run("mount", "-t", "devpts", "devpts", "/dev/pts") rescue nil
            System.spawn("busybox", "telnetd", "-l", "/bin/sh", "-p", "23")
          end
        end
      '')
    ];
  };
}
