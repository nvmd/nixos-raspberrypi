# The last layer of the kernel config, see `./default.nix`. Applies to all
# vendor kernels. For each option set one of:
# * `nixpkgsValue`: don't use the vendor's value, keep the one from nixpkgs
# * a value from `lib.kernel`: neither the vendor's, nor the one from nixpkgs
{ lib, nixpkgsValue }:
{ arch, version }:

with lib.kernel;

{
  # Debug information is needed for BTF, which nixpkgs enables together with
  # what depends on it (`SCHED_CLASS_EXT`)
  DEBUG_INFO_NONE = nixpkgsValue;
  DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT = nixpkgsValue;

  # Hardening
  LEGACY_TIOCSTI = nixpkgsValue;
  DEFAULT_MMAP_MIN_ADDR = nixpkgsValue;

  # 1 MiB, as the certificates of the signed modules fill the log otherwise
  LOG_BUF_SHIFT = nixpkgsValue;

  # Offers the self-test modules, and all of them would be built
  RUNTIME_TESTING_MENU = nixpkgsValue;

  # Other features we don't want to get from the vendor
  F2FS_FS = nixpkgsValue;
  UEVENT_HELPER = nixpkgsValue;
}

# Explicitly disable these Pi 5's RP1 chip drivers on 32-bit ARM, enforcing the vendor kernel config
# No 32-bit Pi device has a RP1 chip, but nixpkgs enables every driver it
# can as a module, and these three divide 64-bit numbers in a
# way that breaks on 32-bit ARM ("__aeabi_uldivmod undefined").
// lib.optionalAttrs (arch != "aarch64") {
  PWM_RP1 = option no;
  I2C_DESIGNWARE_CORE = option no;
  VIDEO_RP1_CFE_DOWNSTREAM = option no;
}
// lib.optionalAttrs (lib.versionAtLeast version "6.18.67") {
  # This option isn't specified explicitly in the vendor config,
  # causing nixpkgs to set it to 'm', changing it from default 'no'.
  # * When enabled, the PCI core doesn't scan ports that have a power supply in
  #   the device tree, and leaves them to a power control driver.
  # * Since 6.18.67 the Pi 5 PCIe slot has such a supply, but no driver that
  #   handles it this way, so devices in the slot aren't found.
  # see also: https://github.com/raspberrypi/linux/commit/c68d8226d082
  PCI_PWRCTRL_SLOT = option no;
}
