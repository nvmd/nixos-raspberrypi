{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./system/boot/loader/raspberrypi
    ./configtxt.nix
    ./udev.nix
    # config.txt is in `config.hardware.raspberry-pi.config-generated`
    ./configtxt-config.nix
  ];

  boot.loader.raspberry-pi = {
    enable = true;
  };

  hardware.raspberry-pi.config.all.options = {
    arm_64bit = {
      enable = true;
      value = true;
    };
    enable_uart = {
      enable = true;
      value = true;
    };
    avoid_warnings = {
      enable = lib.mkDefault true;
      value = lib.mkDefault true;
    };
  };

  boot.consoleLogLevel = lib.mkDefault 7;
  # https://github.com/raspberrypi/firmware/issues/1539#issuecomment-784498108
  # https://github.com/RPi-Distro/pi-gen/blob/master/stage1/00-boot-files/files/cmdline.txt
  boot.kernelParams = [
    "console=serial0,115200n8"
    "console=tty1"
  ];

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    # https://github.com/NixOS/nixos-hardware/issues/631#issuecomment-1584100732
    "usbhid"
    "usb_storage"
    "vc4"

    # vc4 takes over the firmware framebuffer, but needs HDMI DDC (i2c) to bring
    # up the display, for the HDMI DDC and EDID reading to work
    # https://github.com/RPi-Distro/raspberrypi-sys-mods/commit/e5dc38d11080bab400c4ed251e46bb43008bf118
    "i2c_brcmstb"
    # HDMI DDC bus on BCM2835/6/7 boards is driven by i2c-bcm2835, so it is
    # needed for EDID reading there in the same way i2c-brcmstb is on BCM2711/2712
    # https://github.com/RPi-Distro/raspberrypi-sys-mods/commit/30f40408cd997abe8d5bfb46b899e2a2b4d0bb50
    "i2c_bcm2835"

    "pcie_brcmstb" # required for the pcie bus to work
    "reset-raspberrypi" # required for vl805 firmware to load
  ];
  hardware.enableRedistributableFirmware = true;

  environment.systemPackages = with pkgs; [
    raspberrypi-utils
  ];

  # workaround for "modprobe: FATAL: Module <module name> not found"
  # see https://github.com/NixOS/nixpkgs/issues/154163,
  #     https://github.com/NixOS/nixpkgs/issues/154163#issuecomment-1350599022
  nixpkgs.overlays = [
    (final: super: {
      makeModulesClosure = x: super.makeModulesClosure (x // { allowMissing = true; });
    })
  ];
}
