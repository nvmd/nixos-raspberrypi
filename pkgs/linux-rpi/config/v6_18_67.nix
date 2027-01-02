# Options of the vendor defconfigs which nixpkgs changes, brought back
# Generated, don't edit. Exceptions go to ./overrides.nix
#   kernel-config-fixup update 6.18.67 --scope enabled
# https://github.com/raspberrypi/linux/archive/f8b8166895782b81d2e3fb5cc08ee0320298bd98.tar.gz
{ lib }:

with lib.kernel;

let
  common = {
    CMA_SIZE_MBYTES = freeform "5"; # 32 in nixpkgs
    CPU_FREQ_DEFAULT_GOV_ONDEMAND = yes; # n in nixpkgs
    CPU_FREQ_DEFAULT_GOV_SCHEDUTIL = no; # y in nixpkgs
    DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT = no; # y in nixpkgs
    DEBUG_INFO_NONE = yes; # n in nixpkgs
    DEFAULT_MMAP_MIN_ADDR = freeform "4096"; # 32768 in nixpkgs
    F2FS_FS = yes; # m in nixpkgs
    IOSCHED_BFQ = yes; # m in nixpkgs
    IP_PNP = yes; # n in nixpkgs
    LEGACY_TIOCSTI = yes; # n in nixpkgs
    LOGO = yes; # n in nixpkgs
    LOG_BUF_SHIFT = freeform "17"; # 20 in nixpkgs
    NET_CLS_BPF = yes; # m in nixpkgs
    NFS_FS = yes; # m in nixpkgs
    NLS_CODEPAGE_437 = yes; # m in nixpkgs
    NO_HZ_FULL = no; # y in nixpkgs
    NO_HZ_IDLE = yes; # n in nixpkgs
    NR_CPUS = freeform "4"; # 512 in nixpkgs
    OCFS2_DEBUG_MASKLOG = yes; # n in nixpkgs
    PREEMPT = yes; # n in nixpkgs
    PREEMPT_LAZY = no; # y in nixpkgs
    RUNTIME_TESTING_MENU = yes; # n in nixpkgs
    SQUASHFS_FILE_CACHE = yes; # n in nixpkgs
    SQUASHFS_FILE_DIRECT = no; # y in nixpkgs
    STANDALONE = yes; # n in nixpkgs
    UEVENT_HELPER = yes; # n in nixpkgs
    ZSWAP_COMPRESSOR_DEFAULT_LZO = yes; # n in nixpkgs
    ZSWAP_COMPRESSOR_DEFAULT_ZSTD = no; # y in nixpkgs
  };
in
{
  bcm2711.aarch64 = common;
  bcm2712.aarch64 = common;
}
