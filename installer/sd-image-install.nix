{
  config,
  lib,
  modulesPath,
  nixos-images,
  ...
}:

{
  imports = [
    nixos-images.nixosModules.sdimage-installer
  ];

  disabledModules = [
    # disable the sd-image module that nixos-images uses
    (modulesPath + "/installer/sd-card/sd-image-aarch64-installer.nix")
    # disable to use the networkmanager
    # nixpkgs' default installer profile uses networkmanager
    "${nixos-images}/nix/image-installer/wifi.nix"
  ];

  # nixos-images sets this with `mkForce`, thus `mkOverride 40`
  image.baseName =
    let
      cfg = config.boot.loader.raspberry-pi;
    in
    lib.mkOverride 40 "nixos-installer-rpi${cfg.variant}-${cfg.bootloader}";

  # nixpkgs' installer text says root has an empty password,
  # nixos-images sets a random one on every boot.
  # `\n` is replaced with the hostname by agetty
  services.getty.helpLine = lib.mkForce (
    ''
      The "nixos" account has an empty password.
      The "root" password is generated on every boot.

      To log in over ssh as "root" you may use the password shown on tty1.
      To log in as "nixos" you must set a password with `passwd`, or add your
      public key to /home/nixos/.ssh/authorized_keys.
      To keep access across reboots for "root" add your public key to
      /root/.ssh/authorized_keys.

      Use the credentials shown on tty1 to connect.

      To set up a wireless connection, run `nmtui`.
    ''
    + lib.optionalString (
      config.documentation.nixos.enable && config.documentation.doc.enable
    ) "\nRun 'nixos-help' for the NixOS manual."
  );
}
