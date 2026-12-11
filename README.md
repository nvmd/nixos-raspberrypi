# nixos-raspberrypi

Unopinionated Nix flake for infrastructure, vendor packages, kernel, and some optimized third-party packages for [NixOS](https://nixos.org/) running on Raspberry Pi devices.

It will let you deploy [NixOS](https://nixos.org/) fully declaratively in one step with tools like [nixos-anywhere](https://github.com/nix-community/nixos-anywhere/) (note: `kexec` is, unfortunately, not supported)

## Provides bootloader infrastructure

Manages Raspberry Pi firmware partition `/boot/firmware` (the path is configurable with `boot.loader.raspberry-pi.firmwarePath`).

Partition provisioning is integrated with bootloader activation scripts, happening on NixOS generation switch, enabling to use deployment tools like `nixos-anywhere` without any interactive intervention.

Supported boot methods (configurable with `boot.loader.raspberry-pi.bootloader`):
- `kernelboot` (legacy), default for RPi5
- `uboot`, default bootloader for all other boards
- `kernel`, new generation of `kernelboot`, supporting multiple NixOS generations (see [#60](https://github.com/nvmd/nixos-raspberrypi/issues/60), default for RPi5 sd-image/installer images, _recommended_ for new installations.


## Provides vendor kernel packages with matched firmware

`pkgs.linuxAndFirmware.default` contains compatible:
```nix
linuxPackages_rpi<board model>  # Linux kernel
raspberrypifw                   # Raspberry firmware, device trees (DTBs), device overlays
raspberrypiWirelessFirmware     # wireless firmware
```

Latest stable version compatible with the board is selected in the flake module by default.

## Provides 3rd-party optimised packages

overlays, containing vendor, and optimized packages, like `libcamera`, `ffmpeg`, etc.

# Usage

## Adding flake input

```nix
inputs = {
  # follow `main` branch of this repository, considered being stable
  nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";
};

# Optional: Binary cache for the flake
nixConfig = {
  extra-substituters = [
    "https://nixos-raspberrypi.cachix.org"
  ];
  extra-trusted-public-keys = [
    "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
  ];
};
```

### CI cache

The build workflow uses the public `nixos-raspberrypi` Cachix cache in
read-only mode. It requires no Cachix account, repository variables, or Actions
secrets, and it never uploads build results. Cache misses, including outputs
that exist only on a development branch, are built normally by the CI runner.

## Using the flake to create NixOS configuration

There're helper functions intended to be used as a drop-in replacement for
`nixpkgs.lib.nixosSystem`:

- `nixos-raspberrypi.lib.nixosSystem`
- `nixos-raspberrypi.lib.nixosSystemFull` - same as above, but with RPi-optimized overlays applied globally, this may lead to more rebuilds
- `nixos-raspberrypi.lib.nixosInstaller` - same as `nixosSystemFull` but with additional installer-specific modules

All of them take the following additional optional arguments:

- `nixpkgs` – default = nixpkgs of the `nixos-raspberrypi` will be used
- `trustCaches` – default=true, trust binary caches of `nixos-raspberrypi`

```nix
nixosConfigurations.rpi5-demo = nixos-raspberrypi.lib.nixosSystem {
  specialArgs = inputs;
  modules = [
    {
      # Hardware specific configuration, see section below for a more complete
      # list of modules
      imports = with nixos-raspberrypi.nixosModules; [
        raspberry-pi-5.base
        raspberry-pi-5.display-vc4
        raspberry-pi-5.bluetooth
      ];
    }

    ({ config, pkgs, lib, ... }: {
      networking.hostName = "rpi5-demo";

      system.nixos.tags = let
        cfg = config.boot.loader.raspberry-pi;
      in [
        "raspberry-pi-${cfg.variant}"
        cfg.bootloader
        config.boot.kernelPackages.kernel.version
      ];
    })

    # ...

  ];
};
```

See also: <https://github.com/nvmd/nixos-raspberrypi-demo>, [Installers and examples](#installer-configurations-and-configuration-examples).

## Choosing modules corresponding to your hardware

See `flake.nix`, `nixosModules` for a full list of configuration modules for your hardware.
Here is the list of the most important, where `<board>` is one of the:
* `raspberry-pi-02`
* `raspberry-pi-3`
* `raspberry-pi-4`
* `raspberry-pi-5`

```nix
imports = with nixos-raspberrypi.nixosModules; [
  # Base board support modules
  <board>.base

  # (Potentially) All boards
  usb-gadget-ethernet # Configures USB Gadget/Ethernet - Ethernet emulation over USB
  <board>.wireless  # Optional `brcmfmac` wifi kernel module
                    # configuration as provided by firmware-nonfree
  <board>.bluetooth

  # RPi4:
  # import this if you have the display, on rpi4 this is the only display configuration option
  raspberry-pi-4.display-vc4

  # RPi5:
  raspberry-pi-5.page-size-16k  # Optional memory optimization: use 16k pages instead of default 64k for jemalloc, saves memory, reduces fragmentation. May fix any issues caused by the memory page size discrepancy. May cause lots of rebuilds. (only for systems running default rpi5 (bcm2712) kernel with 16k memory page)
  # use one of following for the "PrimaryGPU" configuration:
  raspberry-pi-5.display-vc4  # "regular" display connected
  raspberry-pi-5.display-rp1  # for RP1-connected (DPI/composite/MIPI DSI) display
];
```

## Configure the bootloader and firmware (`config.txt`)

Sane default configuration is provided by the base module for a corresponding Raspberry board, but further configuration is, of course, possible:

Configuration options for the bootloader are in `boot.loader.raspberry-pi` (defined in `modules/system/boot/loader/raspberrypi/default.nix`).

Raspberry's `config.txt` can be configured with `hardware.raspberry-pi.config` options, see `modules/configtxt.nix` as an example (this is the default configuration as provided by RaspberryPi OS, but translated to nix format).

## Options for advanced usage

Options for a more fine-grained control:

- see implementation details in `lib/default.nix`, `lib/internal.nix`
- Use `nixos-raspberrypi.lib.int.nixosSystemRPi` instead of `nixos-raspberrypi.lib.nixosSystem`
- Use regular `nixpkgs.lib.nixosSystem` importing the modules manually, see
below

> [!IMPORTANT]
> When using `nixpkgs.lib.nixosSystem` directly you **must** pass
> `nixos-raspberrypi` in `specialArgs` so that board modules can find the
> flake reference:
> ```nix
> nixpkgs.lib.nixosSystem {
>   specialArgs = { inherit (inputs) nixos-raspberrypi; };
>   modules = [ ... ];
> };
> ```
> The `nixos-raspberrypi.lib.nixosSystem` helpers do this automatically.

```nix
imports = with nixos-raspberrypi.nixosModules; [

  # Required: Add necessary overlays with kernel, firmware, vendor packages
  nixos-raspberrypi.lib.inject-overlays

  # Binary cache with prebuilt packages for the currently locked `nixpkgs`,
  # see `devshells/nix-build-to-cachix.nix` for a list
  trusted-nix-caches

  # Optional: All RPi and RPi-optimised packages to be available in `pkgs.rpi`
  nixpkgs-rpi

  # Optional: add overlays with optimised packages into the global scope
  # provides: ffmpeg_{4,6,7}, kodi, libcamera, vlc, etc.
  # This overlay may cause lots of rebuilds (however many
  #  packages should be available from the binary cache)
  nixos-raspberrypi.lib.inject-overlays-global
];
```

# Installer configurations

The flake provides installation SD card images for Raspberry Pi Zero2, 3, 4, and 5, based on <https://github.com/nix-community/nixos-images>. They have several advantages over the "standard" ones, making the installation more user-friendly: mDNS enabled, `iwd` for easier wlan configuration, etc.

Note: these images are mutable, i.e. they're suitable to be used both as an installation media, and as a ready to use system on the sd-card. The partition table will be expanded to use all the available space during the first boot.
This can helpful for boards with a single storage device option, like RPi Zero/Zero 2.

> [!TIP]
> installer images use new generational bootloader for RPi5 by default (see #60),
> to keep that in your configuration, set `boot.loader.raspberry-pi.bootloader = "kernel"`.
> This is _recommended_ for new installations.

See `nixosConfigurations.rpi{02,4,5}-installer` in `flake.nix`.

SD image can be built with:

```
# By accepting the flake configuration, you can trust our binary cache and
# avoid building the kernel package yourself.
nix --accept-flake-config build .#installerImages.rpi02
nix --accept-flake-config build .#installerImages.rpi3
nix --accept-flake-config build .#installerImages.rpi4
nix --accept-flake-config build .#installerImages.rpi5
```

Randomly generated connection credentials will be displayed on the screen, once the system is booted.

Network access to Raspberry Pi Zero2 (RPi02) boards is also possible via USB Gadget/Ethernet functionality.

Installer images for Raspberry Pi Zero 2, 4, and 5 include `rpi-fw-crypto` and
the deprecated `rpi-otp-private-key` compatibility helper for provisioning or
checking OTP private key state on supported hardware.

> [!TIP]
> You can optionally replace `# YOUR SSH PUB KEY HERE #` in `custom-user-config`
> with your SSH public key to generate the image with your SSH key already baked in

`.#nixosConfigurations.rpi{02,4,5}-installer.config.system.build.toplevel` are included in the binary cache.

# NixOS configuration examples

Sophisticated demo configurations are available in <https://github.com/nvmd/nixos-raspberrypi-demo>.

Installer configurations can also double as the configuration examples.

# Deployment

for example, with `nixos-anywhere` to the system running installer image (will use [disko](https://github.com/nix-community/disko/) to set the disks up):

```shell
nixos-anywhere --flake .#<system> root@<hostname>"
```

or, to an already running system (to change configuration of it):

```shell
nixos-rebuild switch --flake .#<system> --target-host root@<hostname>
```

# Alternative ways to get individual packages

An alternative ways to consume individual packages without overlays are:

- to get it directly from the flake, it will based on stable `nixpkgs` _without_ any of other optimisations transitively applied (i.e. only this particular package is optimised):

```nix
  environment.systemPackages = [
    nixos-raspberrypi.packages.aarch64-linux.vlc
  ];
```

- to get it from `nixos-raspberrypi.legacyPackages.<system>`. Here all overlays are applied.

## Raspberry Pi OTP key utilities

The flake provides Raspberry Pi OTP key utilities:

- `raspberrypi-utils` includes `rpi-fw-crypto`, Raspberry Pi's firmware crypto
  client. Its HMAC operation derives keys without returning the raw OTP private
  key to userspace.
- `rpi-otp-private-key` packages Raspberry Pi's deprecated `rpi-eeprom` helper.
  It remains available for provisioning and explicit legacy-key migration.
- `rpi-otp-derived-key` derives deterministic key material using a required,
  versioned scheme and can emit hex, binary, Ed25519 PEM, or age identities.
- `rpi-otp-derived-key-provision` stages OTP-derived secrets and installs their
  salts for install-time workflows.

They can be consumed directly from the flake:

```nix
environment.systemPackages = [
  nixos-raspberrypi.packages.aarch64-linux.rpi-otp-private-key
  nixos-raspberrypi.packages.aarch64-linux.rpi-otp-derived-key
  nixos-raspberrypi.packages.aarch64-linux.rpi-otp-derived-key-provision
];
```

Or through the Raspberry Pi package overlay:

```nix
environment.systemPackages = with pkgs; [
  rpi-otp-private-key
  rpi-otp-derived-key
  rpi-otp-derived-key-provision
];
```

For a new enrollment, select the firmware-backed scheme explicitly:

```shell
rpi-otp-derived-key \
  --scheme firmware-hmac-v1 \
  --salt-file /etc/machine-id \
  --format age
```

`firmware-hmac-v1` uses a versioned HMAC-SHA256 counter KDF through the firmware
crypto service. `legacy-hkdf-v1` reproduces the original HKDF-SHA256 output but
reads the raw OTP key; use it only to unlock or migrate an existing enrollment.
The command requires `--scheme` because switching schemes changes every derived
key. To migrate encrypted storage, keep a recovery passphrase, unlock with
`legacy-hkdf-v1`, enroll the `firmware-hmac-v1` result in another LUKS keyslot,
verify it, and only then remove the legacy keyslot.

The firmware API requires current Raspberry Pi firmware and a programmed device
private key; key slot 1 is used by default. With secure boot, set
`lock_device_private_key=1` so the authenticated `config.txt` disables raw OTP
reads while HMAC remains available. The module applies this setting by default
when all configured secrets use `firmware-hmac-v1` and the board module exposes
the corresponding firmware configuration option.

This is defense in depth, not a hardware security module. Root-level code can
still access the firmware mailbox or OTP hardware, and an unauthenticated initrd
can request derived keys. Raspberry Pi Zero 2 supports firmware-derived keys but
not Raspberry Pi secure boot, so unattended unlock on that model does not
provide an authenticated-boot boundary. Keep recovery credentials and a backup
of every salt; losing or changing a salt changes the derived key.

## OTP-derived secrets module

`nixosModules.rpi-otp-derived-key` manages named derived-key outputs under
`services.rpiOtpDerivedKey.secrets`. Each secret gets a persistent module-owned
salt under `/var/lib/rpi-otp-derived-key/salt/`; losing that salt rotates the
derived key material. The module supports Raspberry Pi Zero 2, 4, and 5.

```nix
{
  imports = [ nixos-raspberrypi.nixosModules.rpi-otp-derived-key ];

  services.rpiOtpDerivedKey = {
    enable = true;
    secrets.my-app = {
      scheme = "firmware-hmac-v1";
      format = "age";
      path = "/run/rpi-otp-derived-key/my-app";
      before = [ "my-app.service" ];
    };
  };
}
```

Supported formats are `hex`, `binary`, `ed25519`, and `age`. Stage-2 secrets
are generated by oneshot systemd services before `sysinit.target`; use
`secrets.<name>.before` to order consumers after the generated secret.

For initrd consumers, set `neededForBoot = true`. This requires
`boot.initrd.systemd.enable = true` and a bootloader with native initrd secret
support, writes only to `/run/...` paths, and keeps the output owned by
`root:root`. During `switch-to-configuration boot` or
`switch-to-configuration switch`, the module generates the persistent salt
before initrd secrets are appended and fails early if the OTP private key is not
programmed.

```nix
{
  imports = [ nixos-raspberrypi.nixosModules.rpi-otp-derived-key ];

  boot.initrd.systemd.enable = true;

  services.rpiOtpDerivedKey = {
    enable = true;
    secrets.luks-key = {
      scheme = "firmware-hmac-v1";
      format = "hex";
      path = "/run/secrets/luks.key";
      neededForBoot = true;
      # LUKS is the consumer, so it owns the cryptsetup-specific ordering.
      before = [ "cryptsetup-pre.target" ];
    };
  };

  disko.devices.disk.nvme0-luks.content.partitions.luks.content = {
    type = "luks";
    name = "crypted";
    settings.keyFile = "/run/secrets/luks.key";
  };
}
```

The module does not enroll existing LUKS devices by itself. For fresh disko
installs, see [OTP-derived LUKS installs with disko](docs/rpi-otp-derived-key-disko.md).

# Design goals

This is basically [`boot.loader.raspberryPi` options](https://search.nixos.org/options?channel=unstable&show=boot.loader.raspberryPi), which are deprecated in nixpkgs, but updated and improved upon.

Design objectives:

- individually consumable modules and overlays for specific functions
- reuse of the existing nixos/nixpkgs infrastructure and idiomatic approaches to the maximum extent possible
- integration with the existing nixos system activation

## Historical background

This project grew naturally out of the need to configure and extend rather great [tstat's raspberry pi support repository](https://github.com/tstat/raspberry-pi-nix), which we used for some time.

Unfortunately it was virtually impossible to work with it without reengineering the whole thing, so this Flake was born. Inability to use it non-interactively with `nixos-anywhere` was the biggest concern.

We found [`boot.loader.raspberryPi` options](https://search.nixos.org/options?channel=unstable&show=boot.loader.raspberryPi) to be much more idiomatic, easier to extend, and maintain.

This flake strives to keep and improve those properties by keeping it as unopinionated as possible and modular (see [above](#design-goals))

We're still using some of the modules provided by an adapted fork of tstat/raspberry-pi-nix, namely `config.txt` generation module.
