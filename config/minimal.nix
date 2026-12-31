#
# Variant "minimal": no GUI, verbose boot, USB networking in stage-1.
# Use it to bring up / debug the port.
#
# For kernel logs without a working screen, use scripts/debug-bootimg.sh on the
# boot.img of this variant (logs over http on 172.16.42.1:22, see README).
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
  };
}
