#
# Variant "minimal": no GUI, verbose boot, debug access over USB.
# Use it to bring up / debug the port.
#
# Stage-1 SSH (initrd) as root with the keys in config/authorized_keys.
#   Host: ip addr add 172.16.42.2/24 dev <usb-iface>; ssh root@172.16.42.1
#
{ config, lib, ... }:

{
  mobile.beautification = {
    silentBoot = false;
    splash = false;
  };

  mobile.boot.stage-1 = {
    usb.enable = true;
    networking.enable = true;
    ssh.enable = true;
    # The initrd locks root ("root:*"), so log in with the key(s) from
    # config/authorized_keys:  ssh root@172.16.42.1
    contents = [
      { object = ./authorized_keys; symlink = "/root/.ssh/authorized_keys"; }
    ];
  };
}
