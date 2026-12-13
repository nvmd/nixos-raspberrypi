{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.boot.loader.raspberry-pi;
  isAarch64 = pkgs.stdenv.hostPlatform.isAarch64;

  ubootBinName = if isAarch64 then "u-boot-rpi-arm64.bin" else "u-boot-rpi.bin";

  mkBootloader =
    pkgs:
    bootloader {
      inherit pkgs;
      inherit (cfg) nixosGenerationsDir;
      configTxt = cfg.configTxtPackage;

      firmwareInstaller = "${raspberryPiFirmware {
        inherit pkgs;
        firmware = cfg.firmwarePackage;
        configTxt = cfg.configTxtPackage;
      }}";

      nixosGenBuilder = "${kernelbootGenBuilder {
        inherit pkgs;
        deviceTreeInstaller =
          let
            cmd = deviceTree {
              inherit pkgs;
              firmware = cfg.firmwarePackage;
            };
            args = lib.optionalString (!cfg.useGenerationDeviceTree) " -r";
          in
          "${cmd} ${args}";
      }}";

    };

  bootloader = (
    {
      pkgs,
      nixosGenerationsDir,
      configTxt,
      firmwareInstaller,
      nixosGenBuilder,
    }:
    pkgs.replaceVarsWith {
      src = ./generational/nixos-generations-builder.sh;
      isExecutable = true;

      replacements = {
        inherit (pkgs) bash;
        path = pkgs.lib.makeBinPath [
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gnused
          pkgs.util-linux
        ];

        # NixOS-generations -independent
        installFirmwareBuilder = firmwareInstaller;
        # NixOS-generations -dependent
        inherit nixosGenerationsDir nixosGenBuilder;
        # tryboot.txt for boot assessment (`-a`)
        inherit configTxt;
      };
    }
  );

  kernelbootGenBuilder = (
    {
      pkgs,
      deviceTreeInstaller,
    }:
    pkgs.replaceVarsWith {
      src = ./generational/kernelboot-gen-builder.sh;
      isExecutable = true;

      replacements = {
        inherit (pkgs) bash;
        path = pkgs.lib.makeBinPath [
          pkgs.coreutils
        ];

        installDeviceTree = deviceTreeInstaller;
      };
    }
  );

  deviceTree = (
    {
      pkgs,
      firmware,
    }:
    pkgs.replaceVarsWith {
      src = ./generational/install-device-tree.sh;
      isExecutable = true;

      replacements = {
        inherit (pkgs) bash;
        path = pkgs.lib.makeBinPath [
          pkgs.coreutils
        ];

        inherit firmware;
      };
    }
  );

  # installs raspberry's firmware independent of the nixos generations
  # sometimes referred to as "boot code"
  raspberryPiFirmware = (
    {
      pkgs,
      firmware,
      configTxt,
    }:
    pkgs.replaceVarsWith {
      src = ./generational/install-firmware.sh;
      isExecutable = true;

      replacements = {
        inherit (pkgs) bash;
        path = pkgs.lib.makeBinPath [
          pkgs.coreutils
          pkgs.diffutils
        ];

        inherit firmware configTxt;
      };
    }
  );

  # Builders used to write during system activation
  firmwareBuilder = import ./firmware-builder.nix {
    inherit pkgs;
    configTxt = cfg.configTxtPackage;
    firmware = cfg.firmwarePackage;
  };
  kernelbootBuilder = import ./kernelboot-builder.nix {
    inherit pkgs;
    firmwareBuilder = firmwarePopulateCmd;
  };
  ubootBuilder = import ./uboot-builder.nix {
    inherit pkgs ubootBinName;
    inherit (cfg) ubootPackage;
    firmwareBuilder = firmwarePopulateCmd;
    extlinuxConfBuilder = config.boot.loader.generic-extlinux-compatible.populateCmd;
  };

  # Builders exposed via populateCmd, which run on the build architecture
  populateFirmwareBuilder = import ./firmware-builder.nix {
    pkgs = pkgs.buildPackages;
    configTxt = cfg.configTxtPackage;
    firmware = cfg.firmwarePackage;
  };
  populateKernelbootBuilder = import ./kernelboot-builder.nix {
    pkgs = pkgs.buildPackages;
    firmwareBuilder = firmwarePopulateCmd;
  };
  populateUbootBuilder = import ./uboot-builder.nix {
    inherit ubootBinName;
    pkgs = pkgs.buildPackages;
    ubootPackage = cfg.ubootPackage;
    firmwareBuilder = firmwarePopulateCmd;
    extlinuxConfBuilder = config.boot.loader.generic-extlinux-compatible.populateCmd;
  };

  firmwarePopulateCmd = "${populateFirmwareBuilder} ${firmwareBuilderArgs}";
  firmwareBuilderArgs = lib.optionalString (!cfg.useGenerationDeviceTree) " -r";

  # these will receive the top-level path as an argument when invoked as
  # system.build.installBootloader
  builder = {
    # system.build.installBootLoader
    uboot = "${ubootBuilder} -f ${cfg.firmwarePath} -b ${cfg.bootPath} -c";
    kernelboot = lib.concatStringsSep " " [
      "${kernelbootBuilder}"
      "-f ${cfg.firmwarePath}"
      "-c"
    ];
    kernelboot-legacy-unsupported = lib.concatStringsSep " " [
      "${kernelbootBuilder}"
      "-f ${cfg.firmwarePath}"
      "-c"
    ];
    kernel = lib.concatStringsSep " " (
      [
        "${mkBootloader pkgs}"
        "-g ${toString cfg.configurationLimit}"
        "-f ${cfg.firmwarePath}"
      ]
      # Install new generations as indeterminate (./boot-counting.nix).
      # Raspberry Pi 5 does not boot from the shared boot code, so a change
      # there only warns; earlier models do, so it cannot be assessed.
      ++ lib.optionals cfg.bootCounting.enable [
        "-a"
        "-s ${if cfg.variant == "5" then "warn" else "refuse"}"
      ]
      ++ [ "-c" ]
    );
  };

  # firmware: caller must provide `-c <nixos configuration>` and  `-f <firmware target path>`
  # boot: caller must provide `-c <nixos configuration>` and `-b <boot-dir>`
  populateCmds = {
    uboot = {
      firmware = "${populateUbootBuilder}";
      boot = "${populateUbootBuilder}";
    };
    kernelboot = {
      firmware = "${populateKernelbootBuilder}";
      boot = "${populateKernelbootBuilder}";
    };
    kernelboot-legacy-unsupported = {
      firmware = "${populateKernelbootBuilder}";
      boot = "${populateKernelbootBuilder}";
    };
    kernel =
      let
        cmd = lib.concatStringsSep " " [
          "${mkBootloader pkgs.buildPackages}"
          "-g ${toString cfg.configurationLimit}"
        ];
      in
      {
        firmware = "${cmd}";
        boot = "${cmd}";
      };
  };
in

{
  imports = [ ./boot-counting.nix ];

  options = {

    boot.loader.raspberry-pi = {
      enable = lib.mkOption {
        default = false;
        type = lib.types.bool;
        description = ''
          Whether to manage boot firmware, device trees and bootloader
          with this module
        '';
      };

      configTxtPackage = lib.mkOption {
        type = lib.types.package;
        default = pkgs.writeTextFile {
          name = "config.txt";
          text = ''
            # Do not edit!
            # This configuration file is generated from NixOS configuration
            # options `hardware.raspberry-pi.config`.
            # Any manual changes will be overwritten on the next configuration
            # switch.
            ${config.hardware.raspberry-pi.config-generated}
          '';
        };
        description = "The `config.txt` package to use.";
      };

      firmwarePackage = lib.mkPackageOption pkgs "raspberrypifw" {
        default = "raspberrypifw";
        extraDescription = ''
          This package will be used to:
          - install RaspberryPi firmware a.k.a "boot code" from
          - install device tree files from when
            `boot.loader.raspberry-pi.useGenerationDeviceTree == false`.
        '';
      };

      bootPath = lib.mkOption {
        default = "/boot";
        type = lib.types.str;
        description = ''
          Target path for:
          - uboot: extlinux configuration - (extlinux/extlinux.conf, initrd, 
              kernel Image)
          This partition must have set for the bootloader to work:
          - uboot: either GPT Legacy BIOS Bootable partition attribute, or 
                   MBR bootable flag
        '';
      };

      firmwarePath = lib.mkOption {
        default = "/boot/firmware";
        type = lib.types.str;
        description = ''
          Target path for system firmware (DTBs, etc.) and:
          - kernel: system generations,
            `<firmwarePath>/<kernelbootNixosGenerationsDir>` will hold files
            from older generations.
          - uboot: uboot binary
          - kernelboot (legacy): system generations,
            `<firmwarePath>/nixos-kernels` will hold files from older generations.
        '';
      };

      useGenerationDeviceTree = lib.mkOption {
        default = if cfg.bootloader == "kernel" then true else false; # generic-extlinux-compatible defaults to `true`
        type = lib.types.bool;
        description = ''
          Whether to use device tree supplied by:
          - the generation's kernel (when `true`)
          - or from the vendor's firmware package set with
            `boot.loader.raspberry-pi.firmwarePackage` (when `false`)

          `kernelboot` (legacy), `uboot`: Note that this affects all generations,
            regardless of the setting value used in their configurations because
            these bootloaders don't effectively distinguish between
            nixos-generations on the level of FIRMWARE
        '';
      };

      firmwarePopulateCmd = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        description = ''
          Contains the builder command used to populate image of the firmware partition.

          Copies boards' firmware.
          Depending on the chosen bootloader, may also copy bootloader image.

          Honors all relevant module options except the
          - `-c <path-to-default-configuration>`
          - `-f <firmware-target-dir>` arguments,
          which must be specified by the caller of firmwarePopulateCmd.

          Useful to have for sdImage.populateFirmwareCommands
        '';
      };

      bootPopulateCmd = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        description = ''
          Contains the builder command used to populate /boot

          May or may not do anything depending on chosen the bootloader.

          Honors all relevant module options except the
          - `-c <path-to-default-configuration>`
          - `-b <boot-dir>` arguments,
          which must be specified by the caller of bootPopulateCmd.

          Useful to have for sdImage.populateRootCommands
        '';
      };

      bootloader = lib.mkOption {
        default = if cfg.variant == "5" then "kernelboot" else "uboot";
        type = lib.types.enum [
          "kernel"
          "uboot"
          "kernelboot"
          "kernelboot-legacy-unsupported"
        ];
        description = ''
          Bootloader to use:
          - `"uboot"`: U-Boot
          - `"kernel"` (new, generational), `"kernelboot"` (legacy):
            The linux kernel is installed directly into the
            firmware directory as expected by the Raspberry Pi boot process.
            This can be useful for newer hardware that doesn't yet have
            uboot compatibility or less common setups, like booting a
            cm4 with an nvme drive.
        '';
      };

      nixosGenerationsDir = lib.mkOption {
        default = "nixos";
        type = lib.types.str;
        description = ''
          Used only by `kernel` bootloader!
          Directory for nixos generations inside `firmwarePath`.
        '';
      };

      configurationLimit = lib.mkOption {
        default = 4;
        example = 10;
        type = lib.types.int;
        description = ''
          Used only by `kernel` bootloader!

          Maximum number of configurations to keep on FIRMWARE partition.

          This is quite space-consuming, because to keep the NixOS generations 
          as independent as possible the following files are need to be copied
          and kept for each generation (no symlinks allowed):
          * kernel,
          * initrd,
          * DTBs,
          * overlays
          You can specify `os_prefix=` in `config.txt` appropriately to
          temporarily boot the desired nixos generation, e.g. `os_prefix=nixos/103-default/`

          For a maximum number of configurations in the uboot menu see
          `boot.loader.generic-extlinux-compatible.configurationLimit`.
        '';
      };

      variant = lib.mkOption {
        type = lib.types.enum [
          "0"
          "02"
          "1"
          "2"
          "3"
          "4"
          "5"
        ];
        description = "";
      };

      ubootPackage = lib.mkOption {
        default =
          {
            "0" = {
              armhf = pkgs.ubootRaspberryPiZero;
            };
            "02" = {
              aarch64 = pkgs.ubootRaspberryPi_64bit;
            };
            "1" = {
              armhf = pkgs.ubootRaspberryPi;
            };
            "2" = {
              armhf = pkgs.ubootRaspberryPi2;
            };
            "3" = {
              armhf = pkgs.ubootRaspberryPi3_32bit;
              aarch64 = pkgs.ubootRaspberryPi_64bit;
            };
            "4" = {
              aarch64 = pkgs.ubootRaspberryPi_64bit;
            };
            "5" = {
              aarch64 = pkgs.ubootRaspberryPi_64bit;
            };
          }
          .${cfg.variant}.${if isAarch64 then "aarch64" else "armhf"};
      };

    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      warnings = lib.optional (cfg.bootloader == "kernelboot") ''
        RaspberryPi bootloader: "kernelboot" is deprecated, please migrate to "kernel"

        You're using boot.loader.raspberry-pi.bootloader = "${config.boot.loader.raspberry-pi.bootloader}",
        which is deprecated and will be removed in the future versions of nixos-raspberrypi.
        Please migrate to `kernel` bootloader, which provides many advantages over the legacy `kernelboot`.
        See [PR#61](https://github.com/nvmd/nixos-raspberrypi/pull/61) for more information.

        If you still want to keep the behavior of the old bootloader,
        please let us know about your usecase and enforce it explicitly with
        `boot.loader.raspberry-pi.bootloader = "kernelboot-legacy-unsupported"` in your configuration.

        This will ensure that your bootloader stays "kernelboot" even when the default booloader
        will be changed to "kernel" (for selected boards currently using "kernelboot").
        The "-legacy-unsupported" suffix will silence this warning until the final deletion.
      '';

      assertions =
        let
          supportAarch64 = [
            "02"
            "3"
            "4"
            "5"
          ];
        in
        [
          {
            assertion = !pkgs.stdenv.hostPlatform.isAarch64 || lib.elem cfg.variant supportAarch64;
            message = ''
              Only Raspberry Pi versions
              ${lib.concatStringsSep ", " supportAarch64} support aarch64.
            '';
          }
        ];
      boot.loader.grub.enable = false;
      boot.loader.raspberry-pi.firmwarePopulateCmd = populateCmds.${cfg.bootloader}.firmware;
      boot.loader.raspberry-pi.bootPopulateCmd = populateCmds.${cfg.bootloader}.boot;
    })

    (lib.mkIf (cfg.enable && (cfg.bootloader == "kernel")) {
      hardware.raspberry-pi.config = {
        all = {
          options = {
            # https://www.raspberrypi.com/documentation/computers/config_txt.html#os_prefix
            # os_prefix is prepended to the name of any operating system files loaded by the firmware:
            # * kernels,
            # * initramfs,
            # * cmdline.txt,
            # * .dtbs,
            # * overlays.
            # Commonly a directory name, could also be part of the filename such as "test-".
            # Directory prefixes must include the trailing / character.
            os_prefix = {
              enable = true;
              value = "${cfg.nixosGenerationsDir}/default/"; # "nixos/<generation-name>/"
            };
          };
        };
      };
    })

    (lib.mkIf
      (
        cfg.enable
        && (lib.elem cfg.bootloader [
          "kernel"
          "kernelboot"
          "kernelboot-legacy-unsupported"
        ])
      )
      {
        hardware.raspberry-pi.config = {
          all = {
            options = {
              # https://www.raspberrypi.com/documentation/computers/config_txt.html#cmdline
              # https://www.raspberrypi.com/documentation/computers/config_txt.html#kernel
              kernel = {
                enable = true;
                value = "kernel.img";
              };
            };
          };
        };
        hardware.raspberry-pi.extra-config =
          let
            # https://www.raspberrypi.com/documentation/computers/config_txt.html#initramfs
            ramfsfile = "initrd";
            ramfsaddr = "followkernel"; # same as 0 = "after the kernel image"
          in
          ''
            [all]
            initramfs ${ramfsfile} ${ramfsaddr}
          '';

        system = {
          build.installBootLoader = builder.${cfg.bootloader};
          boot.loader.id = "raspberrypi-${cfg.bootloader}";
          boot.loader.kernelFile =
            if lib.versionAtLeast lib.trivial.release "26.11" then
              config.boot.kernelPackages.kernel.target
            else
              pkgs.stdenv.hostPlatform.linux-kernel.target;
        };
      }
    )

    (lib.mkIf (cfg.enable && (cfg.bootloader == "uboot")) {
      hardware.raspberry-pi.config = {
        all = {
          options = {
            kernel = {
              enable = true;
              value = ubootBinName;
            };
          };
        };
      };

      # Enable to manage extlinux' options with its builder/populateCmd ...
      boot.loader.generic-extlinux-compatible = {
        enable = true;
        # if false, don't add FDTDIR to the extlinux conf file to use the device tree
        # provided by firmware. (we usually want this to be false)
        useGenerationDeviceTree = cfg.useGenerationDeviceTree;
      };

      # ... These are also set by generic-extlinux-compatible, but we need to
      # override them here to be able to setup config.txt,firmware, etc
      # before setting up extlinux
      # `lib.mkOverride 60` to override the default, while still allowing
      # consuming modules to override with mkForce
      system = {
        build.installBootLoader = lib.mkOverride 60 (builder.${cfg.bootloader});
        boot.loader.id = lib.mkOverride 60 ("raspberrypi-${cfg.bootloader}+extlinux");
      };
    })

  ];
}
