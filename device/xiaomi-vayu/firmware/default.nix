#
# Proprietary firmware for the POCO X3 Pro, the same set the Tuxphone port
# uses (gitlab.com/alinasrullayev/firmware-xiaomi-vayu). The device tree of
# kernel 7.0 expects qcom/sm8150/Xiaomi/vayu (capital X).
#
{ lib
, fetchurl
, runCommand
}:

let
  rev = "9240ae83a70189c7513666a245a72de2c7aaf698";
  src = fetchurl {
    url = "https://gitlab.com/alinasrullayev/firmware-xiaomi-vayu/-/archive/${rev}/firmware-xiaomi-vayu-${rev}.tar.gz";
    sha512 = "dc94db8d3988c9c7cf64abea0801488e08f528cb6cc7693954f025d160347be8d900823461b3b51bee553f1876b093e8a87dc04ca9b648f82b5609feea2ec57a";
  };
in
runCommand "xiaomi-vayu-firmware" {
  inherit src;
  # We make no claims that it can be redistributed.
  meta.license = lib.licenses.unfree;
} ''
  tar xzf $src
  cd firmware-xiaomi-vayu-${rev}/lib/firmware

  fw=$out/lib/firmware
  mkdir -p $fw
  # GPU (a630_sqe, a640_gmu), Bluetooth (qca), touchscreen (novatek),
  # Wi-Fi board files (ath10k, vendor version: linux-firmware's crashes here)
  cp -r qcom qca novatek ath10k $fw/
  # Path used by the kernel 7.0 device tree
  mv $fw/qcom/sm8150/xiaomi $fw/qcom/sm8150/Xiaomi
''
