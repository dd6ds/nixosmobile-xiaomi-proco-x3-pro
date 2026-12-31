#
# Variant "phosh": touch UI (Phosh / GNOME mobile shell)
#
{ config, lib, pkgs, ... }:

{
  imports = [
    ../examples/phosh/phosh.nix
  ];

  services.xserver.desktopManager.phosh.user = "nixos";

  # Camera app that uses libcamera through PipeWire ("Kamera" in Phosh).
  # Megapixels from the Mobile NixOS example has no profile for this phone.
  environment.systemPackages = [ pkgs.snapshot ];
}
