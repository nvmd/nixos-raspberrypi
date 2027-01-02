{ pkgs, ... }:

let
  listToAttrsWName =
    nameGen: vs:
    builtins.listToAttrs (
      map (v: {
        name = nameGen v;
        value = v;
      }) vs
    );
  listToAttrsWLVer = listToAttrsWName (
    v: "v${builtins.replaceStrings [ "." ] [ "_" ] v.modDirVersion}"
  );

  patches = import ./linux-patches.nix { inherit pkgs; };
  linux = listToAttrsWLVer (import ./linux-sources.nix);

in
listToAttrsWLVer [
  linux.v6_18_67
  linux.v6_18_65
  linux.v6_18_64
  linux.v6_18_59
  linux.v6_18_52
  linux.v6_18_42
  linux.v6_18_39
  linux.v6_18_34
  linux.v6_18_33
  linux.v6_12_87
  linux.v6_12_85
  linux.v6_12_75
  linux.v6_12_47
  linux.v6_12_44
  linux.v6_12_34
  linux.v6_12_25
  linux.v6_6_74
  linux.v6_6_51
  (
    linux.v6_6_31
    // {
      structuredExtraConfig = with pkgs.lib.kernel; {
        # Workaround https://github.com/raspberrypi/linux/issues/6198
        # Needed because NixOS 24.05+ sets DRM_SIMPLEDRM=y which pulls in
        # DRM_KMS_HELPER=y.
        BACKLIGHT_CLASS_DEVICE = yes;
      };
      kernelPatches = with patches; [
        # Fix compilation errors due to incomplete patch backport.
        # https://github.com/raspberrypi/linux/pull/6223
        gpio-pwm_-_pwm_apply_might_sleep
        ir-rx51_-_pwm_apply_might_sleep
      ];
    }
  )
  (
    linux.v6_6_28
    // {
      structuredExtraConfig = with pkgs.lib.kernel; {
        GPIO_PWM = no;
      };
    }
  )
  (
    linux.v6_1_73
    // {
      kernelPatches = with patches; [
        drm-rp1-depends-on-instead-of-select-MFD_RP1
        iommu-bcm2712-don-t-allow-building-as-module
      ];
    }
  )
  (
    linux.v6_1_63
    // {
      kernelPatches = with patches; [
        drm-rp1-depends-on-instead-of-select-MFD_RP1
        iommu-bcm2712-don-t-allow-building-as-module
      ];
    }
  )
]
