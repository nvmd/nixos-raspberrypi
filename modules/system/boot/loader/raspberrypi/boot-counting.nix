# boot.loader.raspberry-pi.bootCounting: systemd's Automatic Boot Assessment
# (https://systemd.io/AUTOMATIC_BOOT_ASSESSMENT/) for the generational
# `kernel` bootloader, using the Raspberry Pi firmware's tryboot. The
# counterpart of boot.loader.systemd-boot.bootCounting, with one try.
#
# - Installing a generation (`nixos-rebuild boot` or `switch`) makes it
#   indeterminate: the builder (`-a`) writes its <N>-default folder,
#   tryboot.txt pointing at it, and /run/systemd/reboot-param, which makes
#   the next `systemctl reboot` a tryboot reboot. config.txt keeps booting
#   the good generation.
# - A boot that reaches boot-complete.target can be blessed
#   (`raspberrypi-bless-boot good`, automatically with `autoBless`):
#   tryboot.txt becomes config.txt.
# - The firmware reads tryboot.txt only once, so any later boot that was not
#   blessed, including after a hang or a failed check, boots the good
#   generation. raspberrypi-tryboot.service then marks the generation bad.
#
# Checks and rebooting a boot that fails them are left to the system, as
# with systemd-boot: order checks before boot-complete.target.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  loader = config.boot.loader.raspberry-pi;
  cfg = loader.bootCounting;

  bless-boot = pkgs.writeShellApplication {
    name = "raspberrypi-bless-boot";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
      pkgs.util-linux
      config.systemd.package
    ];
    text = ''
      firmware=${lib.escapeShellArg loader.firmwarePath}
      gens_dir=${lib.escapeShellArg loader.nixosGenerationsDir}
    ''
    + builtins.readFile ./raspberrypi-bless-boot.sh;
  };
in
{
  options.boot.loader.raspberry-pi.bootCounting = {
    enable = lib.mkEnableOption ''
      Automatic Boot Assessment with the Raspberry Pi firmware's tryboot.
      Installing a generation makes it indeterminate, and the next reboot boots
      it once; it becomes the default only when blessed (see `autoBless`).
      Any reboot before that boots the previous good generation and marks the
      new one bad. Requires the generational `kernel` bootloader and a
      Raspberry Pi 4 or 5 with an EEPROM bootloader that supports tryboot'';

    autoBless = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Bless an indeterminate boot as soon as it reaches
        `boot-complete.target` (`raspberrypi-bless-boot.service`). Off:
        bless with `raspberrypi-bless-boot good`. Without checks ordered
        before `boot-complete.target`, every boot that gets that far is
        blessed.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = bless-boot;
      description = "`raspberrypi-bless-boot`: `status`, `good` and `bad`, like `systemd-bless-boot`.";
    };
  };

  config = lib.mkIf (loader.enable && cfg.enable) (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = loader.bootloader == "kernel";
            message = "boot.loader.raspberry-pi.bootCounting requires boot.loader.raspberry-pi.bootloader = \"kernel\".";
          }
          {
            assertion = lib.elem loader.variant [
              "4"
              "5"
            ];
            message = "boot.loader.raspberry-pi.bootCounting requires a Raspberry Pi 4 or 5: earlier models have no tryboot.";
          }
          {
            assertion = builtins.match "[A-Za-z0-9._-]+" loader.nixosGenerationsDir != null;
            message = "boot.loader.raspberry-pi.bootCounting requires a plain directory name in boot.loader.raspberry-pi.nixosGenerationsDir.";
          }
        ];

        environment.systemPackages = [ bless-boot ];

        # systemd only pulls boot-complete.target in for systemd-boot.
        systemd.targets.boot-complete.wantedBy = [ "multi-user.target" ];

        # Remember which generation a tryboot reboot boots, so the next boot
        # can tell it fell back and mark that generation bad.
        systemd.services.raspberrypi-tryboot = {
          description = "Mark generations bad that fell back from tryboot";
          wantedBy = [ "multi-user.target" ];
          after = [ "local-fs.target" ];
          unitConfig.RequiresMountsFor = [
            loader.firmwarePath
            "/var/lib"
          ];
          restartIfChanged = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${lib.getExe bless-boot} boot";
            ExecStop = "${lib.getExe bless-boot} shutdown";
          };
        };
      }

      (lib.mkIf cfg.autoBless {
        # The counterpart of systemd-bless-boot.service.
        systemd.services.raspberrypi-bless-boot = {
          description = "Mark the current boot as good";
          wantedBy = [ "boot-complete.target" ];
          requires = [ "boot-complete.target" ];
          after = [ "boot-complete.target" ];
          restartIfChanged = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${lib.getExe bless-boot} good";
          };
        };
      })
    ]
  );
}
