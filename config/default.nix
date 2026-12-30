#
# Entry point. build.sh copies this folder to <mobile-nixos>/vayu/ and runs:
#   nix-build vayu --argstr device xiaomi-vayu --argstr variant phosh \
#     --argstr panel tianma -A outputs.android-fastboot-images
#
{ variant ? "phosh", panel ? "tianma", ... }@args:

let
  variantFile = ./. + "/${variant}.nix";
in
if !(builtins.pathExists variantFile)
then builtins.throw "Unknown variant '${variant}' (expected: phosh, minimal)"
else
import ../lib/eval-with-configuration.nix ((builtins.removeAttrs args [ "variant" "panel" ]) // {
  configuration = [
    (import ./common.nix)
    (import variantFile)
    { mobile.device.vayu.panel = panel; }
  ];
})
