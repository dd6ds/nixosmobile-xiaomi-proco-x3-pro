#
# Cameras of the POCO X3 Pro: IMX582 (main) and OV8856 (ultra wide) on the
# CAMSS block, used through libcamera's "simple" pipeline with the software
# ISP (image processing on the GPU, no autofocus). Tuning files from the
# Tuxphone port. Apps reach the cameras through PipeWire (e.g. GNOME Snapshot).
#
{ config, lib, pkgs, ... }:

let
  # libcamera 0.7 looks for <dir>/<ipa name>/<sensor>.yaml; the soft ISP IPA is
  # called "simple". The libcamera data dir stays in the list for the fallback.
  tuning = pkgs.runCommand "vayu-libcamera-tuning" { } ''
    install -Dm644 ${./camera/imx582.yaml} $out/simple/imx582.yaml
    install -Dm644 ${./camera/ov8856.yaml} $out/simple/ov8856.yaml
  '';
  ipaConfigPath = "${tuning}:${pkgs.libcamera}/share/libcamera/ipa";
in
{
  environment.sessionVariables.LIBCAMERA_IPA_CONFIG_PATH = ipaConfigPath;
  systemd.user.services.pipewire.environment.LIBCAMERA_IPA_CONFIG_PATH = ipaConfigPath;
  systemd.user.services.wireplumber.environment.LIBCAMERA_IPA_CONFIG_PATH = ipaConfigPath;

  services.pipewire = {
    enable = lib.mkDefault true;
    wireplumber.enable = lib.mkDefault true;
    # Cameras come from libcamera. The raw V4L2 nodes of CAMSS are not usable
    # cameras on their own and would only show up as dozens of broken devices.
    wireplumber.extraConfig."50-vayu-camera" = {
      "wireplumber.profiles" = {
        main = {
          "monitor.libcamera" = "required";
          "monitor.v4l2" = "disabled";
        };
      };
    };
  };

  # The software ISP allocates its buffers from DMA heaps / udmabuf.
  services.udev.extraRules = ''
    SUBSYSTEM=="dma_heap", GROUP="video", MODE="0660"
    KERNEL=="udmabuf", GROUP="video", MODE="0660"
  '';

  environment.systemPackages = [
    pkgs.libcamera   # `cam -l` lists the cameras
  ];
}
