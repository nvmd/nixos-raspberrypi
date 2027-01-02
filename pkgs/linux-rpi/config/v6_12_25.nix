# this is to enforce some of the "_defconfig" kernel options after nixos
# overrides some of them
# https://raw.githubusercontent.com/raspberrypi/linux/refs/tags/stable_20250428/arch/arm64/configs/bcm2712_defconfig
{ lib }:

let
  common = with lib.kernel; {
    # CRYPTO_AES = module ; # =yes in nixos;
    # CRYPTO_SHA512 = module ; # =yes in nixos;
    NET_CLS_BPF = yes; # =module in nixos;
    NR_CPUS = freeform "4"; # =384 in nixos;

    PREEMPT = yes;
    # override what nixos sets in `linux/kernel/preempt.common-config.nix`
    PREEMPT_VOLUNTARY = no;

    # BINFMT_MISC = module ; # =yes in nixos;
    CMA_SIZE_MBYTES = freeform "5"; # =32 in nixos;
    CPU_FREQ_DEFAULT_GOV_ONDEMAND = yes;
    # override what nixos sets, only one governor can be the default
    CPU_FREQ_DEFAULT_GOV_SCHEDUTIL = no;
    # DRM = module ; # =yes in nixos;
    # F2FS_FS = yes ; # =module in nixos;
    FB_SIMPLE = yes;
    # IKCONFIG = module ; # =yes in nixos;
    # IPV6 = module ; # =yes in nixos;
    IP_PNP = yes;
    IP_PNP_DHCP = yes;
    IP_PNP_RARP = yes;
    LOGO = yes;
    NFS_FS = yes; # =module in nixos;
    NFS_V4 = yes; # =module in nixos;
    NLS_CODEPAGE_437 = yes; # =module in nixos;
    ROOT_NFS = yes;
    # UEVENT_HELPER = yes;
    # UNICODE = module; # =y in nixos
    # USB_SERIAL = module ; # =yes in nixos;
  };
in
{
  bcm2711.aarch64 = common // {
    # LOCALVERSION = "-v8" ; # ="" in nixos;
  };
  bcm2712.aarch64 = common // {
    # LOCALVERSION = "-v8-16k" ; # ="" in nixos;
  };
}
