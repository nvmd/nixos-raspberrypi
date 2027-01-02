let
  # the latter value is retained when can't be merged
  recursiveMerge =
    pkgs:
    with pkgs.lib;
    attrList:
    let
      f =
        attrPath:
        zipAttrsWith (
          n: values:
          if tail values == [ ] then
            head values
          else if all isList values then
            unique (concatLists values)
          else if all isAttrs values then
            f (attrPath ++ [ n ]) values
          else
            last values
        );
    in
    f [ ] attrList;

  mkLinuxFor =
    pkgs: version: models:
    let
      argsFor = (import ../pkgs/linux-rpi/kernels.nix { inherit pkgs; })."v${version}";
      # linux-headers >= 7.3 use __u128 in arm64 UAPI headers, older
      # kernel trees lack the matching typedef in tools/
      # apply the same patch as nixos did https://github.com/NixOS/nixpkgs/pull/581990 (removed in https://github.com/NixOS/nixpkgs/pull/592284)
      inherit (import ../pkgs/linux-rpi/linux-patches.nix { inherit pkgs; }) tools_128bit_types;
      needs_tools_128bit_types =
        let
          # isn't needed for 6.* kernels starting from the ones
          # introduced in https://github.com/NixOS/nixpkgs/pull/592004
          until =
            {
              "6.1" = "6.1.193";
              "6.6" = "6.6.163";
              "6.12" = "6.12.119";
              "6.18" = "6.18.65";
            }
            .${pkgs.lib.versions.majorMinor argsFor.modDirVersion} or "7.3";
        in
        pkgs.lib.versionOlder argsFor.modDirVersion until;
      linuxVersionForModel = rpiModel: {
        # in nixpkgs this is also in pkgs.linuxKernel.packages.<...>
        # see also https://github.com/NixOS/nixos-hardware/pull/927
        # linux_rpi4_v6_6_28 = pkgs.linux_rpi4.override {
        #   argsOverride = linux_v6_6_28_argsOverride pkgs;
        # };

        # as in https://github.com/NixOS/nixpkgs/blob/master/pkgs/top-level/linux-kernels.nix#L91
        "linux_rpi${rpiModel}_v${version}" = pkgs.callPackage ../pkgs/linux-rpi/package.nix (
          recursiveMerge pkgs [
            {
              # argsOverride = argsFor.argsOverride;
              kernelPatches =
                with pkgs.kernelPatches;
                [
                  bridge_stp_helper
                  request_key_helper
                ]
                ++ pkgs.lib.optional (needs_tools_128bit_types) tools_128bit_types;
              # Explicitly disable these Pi 5's RP1 chip drivers on 32-bit ARM, enforcing the vendor kernel config
              # No 32-bit Pi device has a RP1 chip, but nixpkgs enables every driver it
              # can as a module, and these three divide 64-bit numbers in a
              # way that breaks on 32-bit ARM ("__aeabi_uldivmod undefined").
              structuredExtraConfig =
                pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isAarch32 (
                  with pkgs.lib.kernel;
                  {
                    PWM_RP1 = option no;
                    I2C_DESIGNWARE_CORE = option no;
                    VIDEO_RP1_CFE_DOWNSTREAM = option no;
                  }
                )
                // pkgs.lib.optionalAttrs (pkgs.lib.versionAtLeast argsFor.modDirVersion "6.18.67") {
                  # This option isn't specified explicitly in the vendor config,
                  # causing nixpkgs to set it to 'm', changing it from default 'no'.
                  # * When enabled, the PCI core doesn't scan ports that have a power supply in
                  #   the device tree, and leaves them to a power control driver.
                  # * Since 6.18.67 the Pi 5 PCIe slot has such a supply, but no driver that
                  #   handles it this way, so devices in the slot aren't found.
                  # see also: https://github.com/raspberrypi/linux/commit/c68d8226d082
                  PCI_PWRCTRL_SLOT = with pkgs.lib.kernel; option no;
                };
              inherit rpiModel;
            }
            argsFor
          ]
        );

        # https://github.com/NixOS/nixpkgs/blob/master/pkgs/os-specific/linux/kernel/linux-rpi.nix
        # overriding other override like this doesn't work
        # linux_rpi5 = final.linux_rpi4.override {
        #   rpiVersion = 5;
        #   argsOverride.defconfig = "bcm2712_defconfig";
        # };
        # linux_rpi5_v6_6_28 = final.linux_rpi4_v6_6_28.override {
        #   rpiVersion = 5;
        #   argsOverride = (linux_v6_6_28_argsOverride pkgs) // {
        #     defconfig = "bcm2712_defconfig";
        #   };
        # };
      };
    in
    map linuxVersionForModel models;

in
final: prev:
prev.lib.mergeAttrsList (
  builtins.concatLists [
    (mkLinuxFor final "6_18_67" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_65" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_64" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_59" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_52" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_42" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_39" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_34" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_18_33" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_12_87" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_12_85" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_12_75" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_12_47" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_12_44" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_12_34" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_12_25" [
      "02"
      "3"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_6_74" [
      "02"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_6_51" [
      "02"
      "4"
      "5"
    ])
    (mkLinuxFor final "6_6_31" [
      "4"
      "5"
    ])
    (mkLinuxFor final "6_6_28" [
      "4"
      "5"
    ])
    (mkLinuxFor final "6_1_73" [
      "4"
      "5"
    ])
    (mkLinuxFor final "6_1_63" [
      "4"
      "5"
    ])
  ]
)
