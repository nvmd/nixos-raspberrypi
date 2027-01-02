{
  stdenv,
  lib,
  fetchFromGitHub,
  buildLinux,
  rpiModel,
  modDirVersion,
  tag,
  rev ? tag,
  srcHash,
  ...
}@args:

let
  kernelConfig = import ./config { inherit lib; };

  linuxConfig =
    let
      arch = stdenv.hostPlatform.uname.processor;
      mkConfig = name: {
        inherit name arch;
        defconfig = "${name}_defconfig";
        # includes the options enforced from "<name>_defconfig" after nixpkgs
        # overrides some of them, see ./config/default.nix
        structuredExtraConfig =
          kernelConfig.mkStructuredConfig {
            inherit name arch;
            version = modDirVersion;
          }
          // (args.structuredExtraConfig or { });
      };
    in
    {
      # matching first on arch, and the on the board model to easier handle
      # unsupported (arch,board) combinations
      # https://www.raspberrypi.com/documentation/computers/linux_kernel.html#native-build-configuration
      armv6l = {
        "0" = mkConfig "bcmrpi";
        "1" = mkConfig "bcmrpi";
      };
      armv7l = {
        "02" = mkConfig "bcm2709";
        "2" = mkConfig "bcm2709";
        "3" = mkConfig "bcm2709";
        # Raspberry Pi removed the 32-bit bcm2711_defconfig in kernel 6.18.
        # From 6.18 on, the general 32-bit bcm2709_defconfig supports the Pi 4.
        "4" = mkConfig (if lib.versionAtLeast modDirVersion "6.18" then "bcm2709" else "bcm2711");
      };
      aarch64 = {
        "02" = mkConfig "bcm2711";
        "3" = mkConfig "bcm2711";
        "4" = mkConfig "bcm2711";
        "5" = mkConfig "bcm2712";
      };
    }
    .${arch}.${rpiModel};
in
(buildLinux (
  args
  // rec {
    version = "${modDirVersion}-${tag}";
    inherit modDirVersion;
    pname = "linux_rpi-${builtins.elemAt (lib.splitString "_" defconfig) 0}";

    src = fetchFromGitHub {
      owner = "raspberrypi";
      repo = "linux";
      inherit rev;
      hash = srcHash;
    };

    inherit (linuxConfig) defconfig structuredExtraConfig;

    features = {
      efiBootStub = false;
    }
    // (args.features or { });

    kernelPatches = args.kernelPatches or [ ];

    extraMeta =
      if
        (lib.elem rpiModel [
          "0"
          "1"
          "2"
        ])
      then
        {
          platforms = with lib.platforms; arm;
          hydraPlatforms = [ ];
        }
      else
        {
          platforms = with lib.platforms; arm ++ aarch64;
          hydraPlatforms = [ "aarch64-linux" ];
        };

    ignoreConfigErrors = true;

    extraPassthru = {
      # used by kernel config fixup generator
      vendorConfig = { inherit (linuxConfig) name arch defconfig; };
    }
    // (args.extraPassthru or { });

  }
  // (args.argsOverride or { })
)).overrideAttrs
  {
    postConfigure = ''
      # The v7 defconfig has this set to '-v7' which screws up our modDirVersion.
      sed -i $buildRoot/.config -e 's/^CONFIG_LOCALVERSION=.*/CONFIG_LOCALVERSION=""/'
      sed -i $buildRoot/include/config/auto.conf -e 's/^CONFIG_LOCALVERSION=.*/CONFIG_LOCALVERSION=""/'
    '';

    postFixup =
      let
        armArch = if stdenv.hostPlatform.isAarch64 then "arm64" else "arm";
      in
      ''
        # Provide README together with overlays just like `raspberrypifw`
        # (https://github.com/raspberrypi/firmware/) does.
        # Raspberry's bootloader may check if README is present in `overlays/` on
        # the FIRMWARE partition, see:
        # * https://www.raspberrypi.com/documentation/computers/config_txt.html#os_prefix
        # * https://www.raspberrypi.com/documentation/computers/config_txt.html#overlay_prefix

        # `src` is, unfortunately, unset in postPatch for linux, see:
        # * https://github.com/NixOS/nixpkgs/blob/be281b772565298a2e0b18138df2e25cbf838521/pkgs/os-specific/linux/kernel/manual-config.nix#L290
        # * https://github.com/NixOS/nixpkgs/pull/332180
        # assume linux needs only one source archive, so that srcs is always single path

        overlaySrcDir="$srcs/arch/${armArch}/boot/dts/overlays"
        cp "$overlaySrcDir/README" "$out/dtbs/overlays/"
      '';
  }
