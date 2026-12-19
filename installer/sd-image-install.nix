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

}
