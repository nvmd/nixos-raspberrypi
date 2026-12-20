{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  bash,
  gnugrep,
  coreutils,
  binutils-unwrapped,
  diffutils,
  withCpuGovernorConfig ? false,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "raspberrypi-udev-rules";
  version = "20260914";

  # https://github.com/RPi-Distro/raspberrypi-sys-mods/tree/pios/trixie
  src = fetchFromGitHub {
    owner = "RPi-Distro";
    repo = "raspberrypi-sys-mods";
    # tags are `pios/1%<version>`, `%` is escaped for the archive url
    tag = "pios/1%25${finalAttrs.version}";
    hash = "sha256-QlFf0wjPYHRLOSEGsC1Ld2pdOaxXdy/ax0nHS+D9Stk=";
  };

  installPhase = ''
    mkdir -p $out/lib/udev/rules.d
    mkdir -p $out/lib/tmpfiles.d

    # Note: Installing only explicitly listed rules

    rules_usr_lib_src=usr/lib/udev/rules.d
    declare -a rules_usr_lib=(
      # since 20260612 this rule restrict the video group access to
      # `/dev/vcio_{gencmd,crypto}`
      # which are created by the kernels in this flake only since 6.18.xx.
      # `vcgencmd` always needs root privileges on the earlier kernels
      10-vc.rules

      # Disabled: requires the i2cprobe helper script with NixOS path fixes.
      # Likely unnecessary - modern kernels handle I2C/SPI module loading natively.
      # 15-i2c-modprobe.rules

      60-backlight.rules
      60-dma-heap.rules
      # Symlinks gpiochip0 to gpiochip4 for Pi 5 userspace compat (e.g. gpiozero).
      # 60-gpiochip4.rules
      60-i2c-aliases.rules
      ${if withCpuGovernorConfig then "60-ondemand-governor.rules" else ""}
      60-piolib.rules
      # nixpkgs' picotool provides exactly the same rules. enable with
      # `services.udev.packages = [ pkgs.picotool ];`
      # 60-picotool.rules
      61-drm.rules
      70-microbit.rules

      # Hides a NOOBS "SETTINGS" ext4 partition from UDisks.
      # NOOBS was discontinued in 2020 and NixOS was never installed via it.
      # 80-noobs.rules

      # Enables TRIM on Raspberry Pi USB flash drives.
      86-rpi-trim.rules
      # Raises the max transfer size of Raspberry Pi USB mass-storage devices.
      87-usb-storage-maxsectors.rules

      99-com.rules
    )

    tmpfiles_usr_lib_src=usr/lib/tmpfiles.d
    declare -a tmpfiles_usr_lib=(
      ${if withCpuGovernorConfig then "raspberrypi-sys-mods-ondemand-governor.conf" else ""}

      # Gives Raspberry Pi OS's `sudo` group read access to debugfs. NixOS
      # has no such group.
      # sys-kernel-debug.conf
    )

    for i in "''${rules_usr_lib[@]}"; do
      install -vD "$rules_usr_lib_src/$i" $out/lib/udev/rules.d
    done

    for i in "''${tmpfiles_usr_lib[@]}"; do
      install -vD "$tmpfiles_usr_lib_src/$i" $out/lib/tmpfiles.d
    done
  '';

  postFixup = ''
    for i in $out/lib/udev/rules.d/*.rules; do
      substituteInPlace $i \
        --replace-quiet \"/bin/sh \"${bash}/bin/sh \
        --replace-quiet \"/usr/bin/sh \"${bash}/bin/sh \
        --replace-quiet \"/bin/grep \"${lib.getExe gnugrep} \
        --replace-quiet \"/bin/chgrp \"${coreutils}/bin/chgrp \
        --replace-quiet \"/bin/chmod \"${coreutils}/bin/chmod \
        --replace-quiet /usr/bin/test ${coreutils}/bin/test
    done

    substituteInPlace $out/lib/udev/rules.d/99-com.rules \
      --replace-fail '$$(strings ' '$$(${lib.getExe' binutils-unwrapped "strings"} ' \
      --replace-fail '| cmp ' '| ${lib.getExe' diffutils "cmp"} '
  '';

  meta = with lib; {
    description = "A collection of Raspberry Pi-sourced system configuration files and associated scripts";
    homepage = "https://github.com/RPi-Distro/raspberrypi-sys-mods/";
    # https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/master/debian/copyright
    license = licenses.bsd3;
    platforms = platforms.all;
    # buildable by all, but will make sense only on these, obviously
    # platforms = [ "aarch64-linux" "armv7l-linux" "armv6l-linux" ];
  };
})
