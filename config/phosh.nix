#
# Variant "phosh": touch UI (Phosh / GNOME mobile shell)
#
{ config, lib, pkgs, ... }:

{
  imports = [
    ../examples/phosh/phosh.nix
  ];

  services.xserver.desktopManager.phosh.user = "nixos";

  # No console= on the kernel command line: with the console on tty2 (Mobile
  # NixOS' default for Phosh) the screen stays on a text login and Phosh never
  # gets the display ("Atomic commit failed: device busy").
  mobile.boot.defaultConsole = lib.mkForce null;

  # Camera app that uses libcamera through PipeWire ("Kamera" in Phosh).
  # Megapixels from the Mobile NixOS example has no profile for this phone.
  environment.systemPackages = [ pkgs.snapshot pkgs.squeekboard ];

  # On-screen keyboard on by default (otherwise there is no way to type, e.g.
  # the Wi-Fi password, until it is switched on under Settings -> Accessibility).
  programs.dconf.profiles.user.databases = [{
    settings."org/gnome/desktop/a11y/applications".screen-keyboard-enabled = true;
  }];
}
