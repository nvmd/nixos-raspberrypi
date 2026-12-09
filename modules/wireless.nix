{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.hardware.raspberry-pi.wireless;
in
{
  options.hardware.raspberry-pi.wireless = {
    brcmfmac-options.enable = lib.mkEnableOption ''
      the `brcmfmac` module options that Raspberry Pi OS applies for the
      onboard Wi-Fi (`rpi-brcmfmac.conf` from RPi-Distro/firmware-nonfree).

      Since version 2026-11-23 the file explains each option in its comments'';
  };

  config = lib.mkIf cfg.brcmfmac-options.enable (
    let
      wirelessFirmware = pkgs.raspberrypiWirelessFirmware;
      hasModprobeConfig = wirelessFirmware ? brcmfmacModprobeConfig;
    in
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = hasModprobeConfig;
            message = ''
              hardware.raspberry-pi.wireless.brcmfmac-options.enable needs a
              `raspberrypiWirelessFirmware` that ships `rpi-brcmfmac.conf`. ${wirelessFirmware.name} does not
            '';
          }
        ];
      }
      (lib.mkIf hasModprobeConfig {
        environment.etc."modprobe.d/rpi-brcmfmac.conf".source =
          "${wirelessFirmware}/${wirelessFirmware.brcmfmacModprobeConfig}";
      })
    ]
  );
}
