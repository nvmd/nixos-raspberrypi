# Builds the `structuredExtraConfig` of a vendor kernel. Three layers decide
# the value of an option, a later one wins:
# 1. nixpkgs: `common-config.nix`, and `m` for every option it doesn't name
#    (`autoModules`)
# 2. vendor fixup (`./v<version>.nix`): brings back the values of the vendor
#    defconfig which nixpkgs changes. Used if the file is present
# 3. our overrides (`./overrides.nix`): written by hand, skips parts of the
#    vendor fixup, or sets own values
{ lib }:

let
  # Default priority is 100 for common kernel options (see common-config.nix
  # file), we need something lower to override them, but we still want users to
  # override options if they need using lib.mkForce (that has 50 priority)
  mkKernelOverride = lib.mkOverride 90;

  # Value for `./overrides.nix`: drop the vendor fixup of this option, so that
  # the option keeps the value nixpkgs gives it
  nixpkgsValue = null;

  # `./v6_18_67.nix` for 6.18.67, nothing for a version without a file
  vendorFixup =
    version:
    let
      file = ./. + "/v${lib.replaceStrings [ "." ] [ "_" ] version}.nix";
    in
    lib.optionalAttrs (lib.pathExists file) (import file { inherit lib; });
in
{
  inherit nixpkgsValue;

  mkStructuredConfig =
    {
      # name of the vendor config without `_defconfig`, e.g. `bcm2712`
      name,
      # e.g. `aarch64`
      arch,
      version,
      fixup ? vendorFixup version,
      overrides ? import ./overrides.nix { inherit lib nixpkgsValue; } { inherit arch version; },
    }:
    lib.mapAttrs (_: mkKernelOverride) (
      lib.filterAttrs (_: value: value != nixpkgsValue) ((fixup.${name}.${arch} or { }) // overrides)
    );
}
