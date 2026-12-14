# https://github.com/NixOS/nixpkgs/blob/nixos-unstable/pkgs/development/libraries/libraspberrypi/default.nix#L28
# because libraspberrypi is outdated and deprecated
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  dtc,
  ncurses,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "raspberrypi-utils";
  version = "0-unstable-2026-12-14";

  src = fetchFromGitHub {
    owner = "raspberrypi";
    repo = "utils";
    rev = "3e640e9e69bc906b22a558c74e7532c581901ae9";
    hash = "sha256-qClxs6X37Tn6UHGe/0vUrM5+nslXk4mtFkaDQHvR78I=";
  };

  # libpio.pc.in joins ${prefix} with CMAKE_INSTALL_{LIB,INCLUDE}DIR, which
  # are absolute in nixpkgs' cmake hook (NixOS/nixpkgs#144170)
  postPatch = ''
    substituteInPlace piolib/libpio.pc.in \
      --replace-fail '$'{exec_prefix}/@CMAKE_INSTALL_LIBDIR@ @CMAKE_INSTALL_FULL_LIBDIR@ \
      --replace-fail '$'{prefix}/@CMAKE_INSTALL_INCLUDEDIR@ @CMAKE_INSTALL_FULL_INCLUDEDIR@
  '';

  buildInputs = [
    dtc # dtmerge depends on libfdt
    ncurses
  ];

  nativeBuildInputs = [ cmake ];

  cmakeFlags = [
    # Version reported by libpio.pc. Raspberry Pi OS passes the upstream
    # snapshot date (e.g. 20261202), derive the same from `version`
    (lib.cmakeFeature "PIOLIB_VERSION" (
      lib.replaceStrings [ "-" ] [ "" ] (lib.removePrefix "0-unstable-" finalAttrs.version)
    ))
  ];

  meta = with lib; {
    description = "A collection of scripts and simple applications for Raspberry Pi hardware";
    homepage = "https://github.com/raspberrypi/utils";
    license = licenses.bsd3;
    platforms = [
      "armv6l-linux"
      "armv7l-linux"
      "aarch64-linux"
    ];
    maintainers = with maintainers; [ kazenyuk ];
  };
})
