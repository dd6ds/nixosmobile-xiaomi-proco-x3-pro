#
# Mobile NixOS device definition: Xiaomi POCO X3 Pro (vayu), Snapdragon 860 (SM8150)
#
# Not part of upstream Mobile NixOS. Kernel, patches, firmware and boot
# parameters follow the Tuxphone port (github.com/dd6ds/Poco_X3_Pro-tux-phone),
# which boots on this phone; boot.img offsets follow postmarketOS.
#
{ config, lib, pkgs, ... }:

let
  inherit (lib) mkDefault mkOption types;
  cfg = config.mobile.device.vayu;
in
{
  imports = [
    ./qcom-services.nix
    ./camera.nix
  ];

  options.mobile.hardware.socs.qualcomm-sm8150.enable = mkOption {
    type = types.bool;
    default = false;
    internal = true;
    description = "Enable when SOC is Qualcomm SM8150";
  };

  options.mobile.device.vayu.panel = mkOption {
    type = types.enum [ "tianma" "huaxing" ];
    default = "tianma";
    description = ''
      Display panel of this phone. Both exist in the POCO X3 Pro; the wrong one
      gives a black screen. Settings → About → "Display" in MIUI, or try the
      other one.
    '';
  };

  config = {
    mobile.device.name = "xiaomi-vayu";
    mobile.device.identity = {
      name = "POCO X3 Pro";
      manufacturer = "Xiaomi";
    };
    mobile.device.supportLevel = "unsupported";

    mobile.hardware = {
      soc = "qualcomm-sm8150";
      ram = 1024 * 6;
      screen = {
        width = 1080; height = 2400;
      };
    };
    mobile.system.system = "aarch64-linux";

    # ---- Kernel ----------------------------------------------------------
    mobile.boot.stage-1.kernel = {
      package = pkgs.callPackage ./kernel { };
      modular = true;
      useStrictKernelConfig = mkDefault false;
    };

    boot.kernelParams = [
      # The camera clock controller probes late, so rpmhpd would keep its
      # boot-time votes; the modem then crashes on its first wake-up.
      "fw_devlink.sync_state=timeout"
      "console=tty0"
    ];

    # ---- Firmware --------------------------------------------------------
    hardware.enableRedistributableFirmware = true;
    mobile.device.firmware = pkgs.callPackage ./firmware { };
    mobile.device.enableFirmware = true;

    # GPU + touchscreen firmware are needed early (DRM_MSM and touch are built in).
    mobile.boot.stage-1.firmware = [
      (pkgs.runCommand "vayu-initrd-firmware" { } ''
        fw=${config.mobile.device.firmware}/lib/firmware
        mkdir -p $out/lib/firmware/qcom/sm8150/Xiaomi/vayu $out/lib/firmware/novatek
        cp -v $fw/qcom/a630_sqe.fw $fw/qcom/a640_gmu.bin $out/lib/firmware/qcom/
        cp -v $fw/qcom/sm8150/Xiaomi/vayu/a640_zap.mbn $out/lib/firmware/qcom/sm8150/Xiaomi/vayu/
        cp -v $fw/novatek/j20s_novatek_ts* $out/lib/firmware/novatek/
      '')
    ];

    # Adreno 640: tiled rendering (GMEM) hangs the GPU, render to sysmem.
    environment.variables.FD_MESA_DEBUG = "sysmem";

    # ---- Android boot image ---------------------------------------------
    mobile.system.type = "android";
    mobile.system.android = {
      device_name = "vayu";
      # vayu is a non-A/B device with a dedicated recovery partition.
      ab_partitions = false;
      # The rootfs does not fit "system" (dynamic "super" partition);
      # like postmarketOS and Tuxphone, it is flashed to "userdata".
      system_partition_destination = "userdata";
      bootimg.flash = {
        offset_base = "0x00000000";
        offset_kernel = "0x00008000";
        offset_ramdisk = "0x01000000";
        offset_second = "0x00f00000";
        offset_tags = "0x00000100";
        pagesize = "4096";
      };
      appendDTB = [
        "dtbs/qcom/sm8150-xiaomi-vayu-${cfg.panel}.dtb"
      ];
    };

    # ---- USB gadget (adb / rndis networking) ---------------------------
    mobile.usb.mode = "gadgetfs";
    mobile.usb.idVendor = mkDefault "18D1";  # Google
    mobile.usb.idProduct = mkDefault "D001"; # "Nexus 4"
    mobile.usb.gadgetfs.functions = {
      adb = "ffs.adb";
      mass_storage = "mass_storage.0";
      rndis = "rndis.usb0";
    };
  };
}
