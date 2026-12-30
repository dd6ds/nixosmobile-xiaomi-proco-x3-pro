#
# Variant "minimal": no GUI, verbose boot, debug access over USB.
# Use it to bring up / debug the port.
#
# On the computer (USB network, the phone is 172.16.42.1):
#   ip addr add 172.16.42.2/24 dev <usb-iface>
#   scripts/phone-shell.sh            # root shell via telnet (port 23), no login
#   ssh root@172.16.42.1              # dropbear with config/authorized_keys
#
# WARNING: the telnet shell needs no password. It only listens on the USB
# network and only in this debug variant.
#
{ config, lib, pkgs, ... }:

{
  mobile.beautification = {
    silentBoot = false;
    splash = false;
  };

  mobile.boot.stage-1 = {
    usb.enable = true;
    networking.enable = true;
    ssh.enable = true;
    contents = [
      { object = ./authorized_keys; symlink = "/root/.ssh/authorized_keys"; }
    ];
    tasks = [
      (pkgs.writeText "debug-telnetd-task.rb" ''
        # Root shell on the USB network without login (debug variant only).
        class Tasks::DebugTelnetd < SingletonTask
          def initialize()
            add_dependency(:Target, :Networking)
            Targets[:SwitchRoot].add_dependency(:Task, self)
          end

          def run()
            System.spawn("busybox", "telnetd", "-l", "/bin/sh", "-p", "23", "-b", "172.16.42.1")
          end
        end
      '')
    ];
  };
}
