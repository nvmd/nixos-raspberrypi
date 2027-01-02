{
  lib,
  fetchFromGitHub,
  fetchpatch2,
  callPackage,
  ffmpeg,
  ffmpegVariant ? "small",
}:

let
  # https://github.com/jc-kynesim/rpi-ffmpeg/commits/dev/6.1.1/rpi_import_1/
  # ffmpegVersion = "6.1.1";
  # rpiFfmpegSrc = fetchFromGitHub {
  #   owner = "jc-kynesim";
  #   repo  = "rpi-ffmpeg";
  #   rev   = "dev/${ffmpegVersion}/rpi_import_1";
  #   hash  = "sha256-A5+aGmYijEH+GPRCHpGpK742Bvu/cT6R2ZezIE8S6h4=";
  #   # hash  = lib.fakeHash;
  # };
  # https://github.com/jc-kynesim/rpi-ffmpeg/commits/test/6.0.1/main
  ffmpegVersion = "6.0.1";
  rpiFfmpegSrc = fetchFromGitHub {
    owner = "jc-kynesim";
    repo = "rpi-ffmpeg";
    # rev   = "test/${ffmpegVersion}/main";
    rev = "fa6bc5dc62b4fb98f25701424e00cd17a8dabe6d";
    hash = "sha256-p/33/Fe+pz9pIuYH7gYjGTi3uOnGYCxHenkqOpC+LBA=";
    # hash  = lib.fakeHash;
  };
  # see also for configure flags
  # https://github.com/jc-kynesim/rpi-ffmpeg/blob/test/6.0.1/main/pi-util/conf_native.sh#L110

in
callPackage ./ffmpeg-rpi.nix {
  inherit ffmpeg;
  version = ffmpegVersion;
  source = rpiFfmpegSrc;
  inherit ffmpegVariant;
  # patches fo svt-av1 3.x and 4.x support in rpi-ffmpeg 6.0.1
  # nixpkgs dropped these patches since 6.1.7 already contains them
  extraPatches = [
    (fetchpatch2 {
      name = "unbreak-svt-av1-3.0.0.patch";
      url = "https://git.ffmpeg.org/gitweb/ffmpeg.git/patch/d1ed5c06e3edc5f2b5f3664c80121fa55b0baa95";
      hash = "sha256-2NVkIhQVS1UQJVYuDdeH+ZvWYKVbtwW9Myu5gx7JnbA=";
    })
    (fetchpatch2 {
      name = "svt-av1-4.0.0-compat.patch";
      url = "https://git.ffmpeg.org/gitweb/ffmpeg.git/patch/a5d4c398b411a00ac09d8fe3b66117222323844c";
      hash = "sha256-peIXXU5+5DRQc3Xdpz5V+xIN7Vohs0Dlal6mHiMryXc=";
    })
  ];
}
