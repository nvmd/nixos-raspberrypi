{
  lib,
  fetchFromGitHub,
  callPackage,
  ffmpeg,
  ffmpegVariant ? "small",
}:

let
  # https://github.com/jc-kynesim/rpi-ffmpeg/commits/release/4.4/rpi_import_1/
  ffmpegVersion = "4.4";
  rpiFfmpegSrc = fetchFromGitHub {
    owner = "jc-kynesim";
    repo = "rpi-ffmpeg";
    rev = "release/${ffmpegVersion}/rpi_import_1";
    hash = "sha256-n+0/S51WrogVkrpmngDRw/0EC46OsTIxegyrw6S+Xbk=";
  };

in
callPackage ./ffmpeg-rpi.nix {
  inherit ffmpeg;
  version = ffmpegVersion;
  source = rpiFfmpegSrc;
  inherit ffmpegVariant;
  # nixpkgs' texinfo-7.1.patch targets doc/t2h.pm from 4.4.8, but
  # rpi-ffmpeg 4.4 is based on 4.4.3. Docs are disabled anyway.
  excludePatches = [ "texinfo-7.1.patch" ];
}
