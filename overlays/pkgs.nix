final: prev: {

  ffmpeg = final.ffmpeg_8;
  ffmpeg-headless = final.ffmpeg_8-headless;
  ffmpeg-full = final.ffmpeg_8-full;

  ffmpeg_4 = (
    prev.callPackage ../pkgs/ffmpeg_4-rpi.nix {
      ffmpeg = prev.ffmpeg_4;
    }
  ); # small
  ffmpeg_4-headless = final.ffmpeg_4.override {
    ffmpegVariant = "headless";
  };
  ffmpeg_4-full = final.ffmpeg_4.override {
    ffmpegVariant = "full";
  };

  ffmpeg_6 = (
    prev.callPackage ../pkgs/ffmpeg_6-rpi.nix {
      ffmpeg = prev.ffmpeg_6;
    }
  ); # small
  ffmpeg_6-headless = final.ffmpeg_6.override {
    ffmpegVariant = "headless";
  };
  ffmpeg_6-full = final.ffmpeg_6.override {
    ffmpegVariant = "full";
  };

  ffmpeg_7 = (
    prev.callPackage ../pkgs/ffmpeg_7-rpi.nix {
      ffmpeg = prev.ffmpeg_7;
    }
  ); # small
  ffmpeg_7-headless = final.ffmpeg_7.override {
    ffmpegVariant = "headless";
  };
  ffmpeg_7-full = final.ffmpeg_7.override {
    ffmpegVariant = "full";
  };

  ffmpeg_8 = (
    prev.callPackage ../pkgs/ffmpeg_8-rpi.nix {
      ffmpeg = prev.ffmpeg_8;
    }
  ); # small
  ffmpeg_8-headless = final.ffmpeg_8.override {
    ffmpegVariant = "headless";
  };
  ffmpeg_8-full = final.ffmpeg_8.override {
    ffmpegVariant = "full";
  };

  kodi =
    (prev.kodi.overrideAttrs (old: {
      pname = old.pname + "-rpi";
      buildInputs = old.buildInputs ++ [ final.dav1d ];
      cmakeFlags =
        let
          enableFeature =
            enable: feature:
            assert (prev.lib.isString feature);
            "-DENABLE_${feature}=${if enable then "ON" else "OFF"}";
        in
        old.cmakeFlags
        ++ [
          "-DENABLE_INTERNAL_DAV1D=OFF"
        ]
        ++ [
          # inspired by being hardcoded in libreelec
          # leaving because this is potentially due to performance considerations
          "-DENABLE_LCMS2=OFF"
        ]
        ++ [
          (enableFeature true "NEON")
          (enableFeature false "VAAPI")
        ]
        ++ [
          "-DENABLE_CEC=ON"
          "-DENABLE_AVAHI=ON"
          #-DAPP_RENDER_SYSTEM=
        ];
    })).override
      {
        vdpauSupport = false;
      };

  kodi-gbm = final.kodi.override {
    gbmSupport = true;
  };

  kodi-wayland = final.kodi.override {
    waylandSupport = true;
    # nixos defaults to "gl" for wayland, but libreelec uses "gles"
    # renderSystem = "gles";
  };

  libcamera = final.libcamera_rpi;

  libcamera_rpi = prev.libcamera.overrideAttrs (old: rec {
    pname = old.pname + "-rpi";
    version = "0.8.0+rpt20261104";

    src = prev.fetchFromGitHub {
      owner = "raspberrypi";
      repo = "libcamera";
      tag = "v${version}";
      hash = "sha256-mw712B2f6nAOdoulJESYIf7+vbLGIafsMX4XXfOP4LI=";
    };

    mesonFlags = old.mesonFlags ++ [
      # add flags that raspberry suggests, but nixpkgs doesn't include
      "--buildtype=release"
      "-Dpipelines=rpi/vc4,rpi/pisp"
      "-Dipas=rpi/vc4,rpi/pisp"
      "-Dgstreamer=enabled"
      "-Dtest=false"
      "-Dcam=disabled"
      "-Dpycamera=enabled"
      (prev.lib.mesonEnable "libunwind" false)
      (prev.lib.mesonEnable "rpi-awb-nn" false) # needs tensorflow-lite
    ];

    meta = old.meta // {
      homepage = "https://github.com/raspberrypi/libcamera";
      changelog = "https://github.com/raspberrypi/libcamera/releases/tag/v${version}";
    };
  });

  vlc = prev.vlc.overrideAttrs (
    finalAttrs: old: {
      pname = old.pname + "-rpi";
      version = "3.0.24-0+deb13u1+rpt3";

      # https://github.com/RPi-Distro/vlc/commits/pios/trixie
      src = prev.fetchFromGitHub {
        owner = "RPi-Distro";
        repo = "vlc";
        # tags are `pios/1%<version>`, `%` is escaped for the archive url
        tag = "pios/1%25${finalAttrs.version}";
        hash = "sha256-+nbD/2TzxYmvCqYZvMUCjSpwo99xqcw64yNr9S8aR3w=";
      };
    }
  );

}
