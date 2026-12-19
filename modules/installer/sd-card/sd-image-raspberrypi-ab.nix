# Raspberry Pi SD card image with A/B boot slots
# built by systemd-repart (`image.repart`).
# The image is `system.build.image`, written to `$out/<image.baseName>.raw.zst`.
#
# GPT layout. `autoboot.txt` refers to the partitions by number:
# 1  bootconfig  FAT32, label BOOTCONFIG  33 MiB        autoboot.txt,
#                                                       (optionally bootcode.bin, start.elf placeholder
#                                                        for the boards without EEPROM)
# 2  boot_a      FAT32, label BOOT_A      bootSlotSize  firmware, config.txt, kernel, initrd
# 3  boot_b      FAT32, label BOOT_B      bootSlotSize  only the _boot_b marker file in the image
# 4  nixos       ext4,  label nixos       fitted        root file system, grows on first boot
#
# `hybridMBR` (enabled by default, needed for the boards earlier than RPi4):
# * creates MBR entries for partitions 1-3
# * MBR entry 4 is the protective 0xee entry,
#   so the partition 4 (nixos) is only in GPT, but for the Linux kernel it's ok

{
  config,
  pkgs,
  lib,
  modulesPath,
  ...
}:
let
  cfg = config.sdImageAB;
  rpi = config.boot.loader.raspberry-pi;
  toplevel = config.system.build.toplevel;
  buildPkgs = pkgs.buildPackages;

  bootSlot = slot: {
    contents."/".source = bootSlotContents slot;
    repartConfig = fatPartition "boot_${slot}" cfg.bootSlotSize;
  };

  bootSlotContents =
    slot:
    let
      content = {
        # we don't have any previous system generation, so populate
        # only slot a, leaving slot b empty
        a = "${rpi.firmwarePopulateCmd} -c ${toplevel} -f $out";
        b = "";
      };
    in
    buildPkgs.runCommand "rpi-boot-slot-${slot}" { } ''
      mkdir -p $out
      ${content.${slot}}
      touch $out/_boot_${slot}
    '';

  # /boot in the root file system, with the mount point of the boot slot
  rootBootContents = buildPkgs.runCommand "rpi-root-boot" { } ''
    mkdir -p $out/firmware
    ${rpi.bootPopulateCmd} -c ${toplevel} -b $out
  '';

  autobootTxt = pkgs.writeText "autoboot.txt" ''
    [all]
    tryboot_a_b=1
    boot_partition=2
    [tryboot]
    boot_partition=3
  '';

  fatPartition = label: sizeMiB: {
    Type = "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7"; # GPT type "Microsoft basic data"
    Format = "vfat";
    Label = label;
    SizeMinBytes = "${toString sizeMiB}M";
    SizeMaxBytes = "${toString sizeMiB}M";
    # Flags = "0x1"; # bit 0, RequiredPartition
  };

in
{
  imports = [
    (modulesPath + "/profiles/base.nix")
    (modulesPath + "/image/repart.nix")
  ];

  options.sdImageAB = {
    bootSlotSize = lib.mkOption {
      type = lib.types.ints.positive;
      default = 512;
      description = ''
        Size of each boot slot partition (boot_a, boot_b) in MiB.

        Each slot holds the firmware, and the nixos generations (kernel,
        initrds, device overlays).
        Managed by the bootloader `boot.loader.raspberry-pi`.
      '';
    };

    hybridMBR = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to add a hybrid MBR.
        Needed by the boards whose boot code doesn't read GPT
        (Raspberry Pi 0 to 3, Zero 2 W).
      '';
    };

    bootconfig = {
      includeBootcode = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Whether to put `bootcode.bin` and an empty `start.elf` on the
          bootconfig partition.
          Boards without EEPROM bootloader (Raspberry Pi 0 to 3, Zero 2 W)
          need them there to read `autoboot.txt`.
        '';
      };

      autobootTxt = lib.mkOption {
        type = lib.types.path;
        default = autobootTxt;
        description = ''
          The `autoboot.txt` file derivation.
        '';
      };
    };

    nixPathRegistrationFile = lib.mkOption {
      type = lib.types.str;
      default = "/nix-path-registration";
      description = ''
        Location of the file containing the input for `nix-store --load-db`
        once the machine has booted.
        The image writes the file under the file name of this path to the top
        directory of the root partition.
        If the root partition is not mounted at `/`, set this to its mount point +
        the file name, for example `/persist/nix-path-registration`.
      '';
    };
  };

  config = {
    fileSystems."/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
      options = [ "noatime" ];
      autoResize = true;
    };
    # Which slot is mounted and how the other slot is updated is decided by
    # the bootloader. The image mounts slot A.
    fileSystems."/boot/firmware" = {
      device = "/dev/disk/by-label/BOOT_A";
      fsType = "vfat";
      options = [
        "noatime"
        "noauto"
        "x-systemd.automount"
        "x-systemd.idle-timeout=1min"
      ];
    };

    image.repart = {
      enable = true;
      name = "nixos-image-rpi${rpi.variant}-${rpi.bootloader}";
      compression.enable = true;

      partitions = {
        "10-bootconfig" = {
          contents = {
            "/autoboot.txt".source = cfg.bootconfig.autobootTxt;
          }
          // lib.optionalAttrs cfg.bootconfig.includeBootcode {
            # The boot ROM of the boards without EEPROM bootloader loads
            # bootcode.bin from the first partition only
            # https://forums.raspberrypi.com/viewtopic.php?p=2384725#p2384725
            "/bootcode.bin".source = "${rpi.firmwarePackage}/share/raspberrypi/boot/bootcode.bin";
            # Must be present so that `bootcode.bin` treats this partition as
            # bootable and reads `autoboot.txt`.
            # An empty file is enough because `bootcode.bin` actually loads
            # the `start.elf` from the partition selected by `autoboot.txt`
            # https://forums.raspberrypi.com/viewtopic.php?p=2385234#p2385234
            "/start.elf".source = buildPkgs.emptyFile;
          };
          # FAT16 would suffice, but repart forces FAT32, therefore
          # we're creating the smallest possible valid FAT32 partition, which
          # is 33MiB in whole MiB (must be 65525 clusters or more)
          repartConfig = fatPartition "bootconfig" 33;
        };
        "20-boot-a" = bootSlot "a";
        "30-boot-b" = bootSlot "b";
        "40-root" = {
          storePaths = [ toplevel ];
          contents =
            let
              closure = buildPkgs.closureInfo { rootPaths = [ toplevel ]; };
            in
            {
              # allow `nixPathRegistrationFile` to be renamed, but still
              # "bind" to "/"
              "/${baseNameOf cfg.nixPathRegistrationFile}".source = "${closure}/registration";
              "/boot".source = rootBootContents;
            };
          repartConfig = {
            Type = "root";
            Format = "ext4";
            Label = "nixos";
            Minimize = "guess";
            # # bit 2, LegacyBIOSBootable: U-Boot's `bootflow scan` looks for
            # # `extlinux.conf` only on partitions with this attribute, and only
            # # on partition 1 when no partition has it
            # Flags = "0x4";
          };
        };
      };

    };

    # `lib.mkOverride 60` to override the definition in nixpkgs
    # image/repart.nix, while still allowing consuming modules to override
    # with mkForce
    system.build.image = lib.mkOverride 60 (
      config.image.repart.image.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ buildPkgs.gptfdisk ];
        postBuild =
          (old.postBuild or "")
          + ''
            # This is what disabled `Flags=` attributes above should achieve
            # systemd-repart passes `Flags=` to libfdisk as bit numbers, and
            # libfdisk up to util-linux 2.42.4 rejects the whole list when it has
            # a bit from 0 to 2 (systemd#35591, util-linux#3353).
            # This fixup can be removed once the util-linux with the commit 3ea35fa75f20
            # is released (>2.42.4)
            sgdisk \
              -A 1:set:0 -A 2:set:0 -A 3:set:0 \
              -A 4:set:2 \
              ${config.image.baseName}.raw
          ''
          + lib.optionalString cfg.hybridMBR ''
            # With the `0xEE` entry explicitly put last, MBR entries 1 to 3
            # are GPT partitions 1 to 3, so the partition numbers in
            # `autoboot.txt` are the same in both tables.
            sgdisk --hybrid=1:2:3:EE ${config.image.baseName}.raw

            for n in 1 2 3; do
              # Set type `0x0c` as in Raspberry's images
              sfdisk --label-nested dos --part-type ${config.image.baseName}.raw $n c
            done

            sfdisk --dump --label-nested dos ${config.image.baseName}.raw
          ''
          + ''
            sfdisk --dump ${config.image.baseName}.raw
          '';
      })
    );

    systemd.repart = {
      enable = true;
      # grow the root partition on the first-boot
      partitions."40-root".Type = "root";
    };

    # register the nix store paths in a nix database on the first boot
    # adopted from nixpkgs' nixos/modules/installer/sd-card/sd-image.nix
    systemd.services.register-nix-paths =
      let
        inherit (cfg) nixPathRegistrationFile;
      in
      {
        description = "Register Nix Store Paths";
        wantedBy = [ "sysinit.target" ];
        before = [
          "sysinit.target"
          "shutdown.target"
          "nix-daemon.socket"
          "nix-daemon.service"
        ];
        after = [ "local-fs.target" ];
        conflicts = [ "shutdown.target" ];

        restartIfChanged = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        unitConfig = {
          DefaultDependencies = false;
          ConditionPathExists = nixPathRegistrationFile;
        };

        script = ''
          ${lib.getExe' config.nix.package.out "nix-store"} --load-db < ${nixPathRegistrationFile}

          # nixos-rebuild also requires a "system" profile and an /etc/NIXOS tag.
          touch /etc/NIXOS
          ${lib.getExe' config.nix.package.out "nix-env"} -p /nix/var/nix/profiles/system --set /run/current-system

          # Prevents this from running on later boots.
          rm -f ${nixPathRegistrationFile}
        '';
      };
  };
}
