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
  version = "0-unstable-2026-12-11";

  src = fetchFromGitHub {
    owner = "raspberrypi";
    repo = "utils";
    rev = "f35f8bb97d39ed91d1f8adf5a2d5ab1ed50ecd3c";
    hash = "sha256-qUE4LSri3CDMKWPxqItGVVqfSBWyGa8XGbkcOexqHos=";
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
