{
  lib,
  fetchFromGitHub,
  rustPlatform,
  pkg-config,
  zstd,
}:

rustPlatform.buildRustPackage rec {
  pname = "pisugar-power-manager-rs";
  version = "2.4.1";

  src = fetchFromGitHub {
    owner = "PiSugar";
    repo = "pisugar-power-manager-rs";
    rev = "v${version}";
    sha256 = "sha256-irzyVKuOBBTpFD7ivgq720+OsesgcapCad446Dk2JWk=";
  };

  cargoHash = "sha256-qdx6341o7gluFyCkmF9iY8qqvgNieADYv0X+HkIn2lM=";

  # zstd-sys links the system zstd, found with pkg-config, wherever
  # nixpkgs' cargo setup hook sets ZSTD_SYS_USE_PKG_CONFIG (from 26.11).
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ zstd ];

  postPatch = ''
    sed -e 's#.*replace-with.*##' -i .cargo/config.toml
  '';

  postInstall = ''
    examples_src=scripts
    declare -a examples=(
      BootWatchdogPiSugar3.sh
      PiSugarSButtonActive.sh
      SoftwareWatchdogPiSugar3.sh
      power-on-off.sh
      readme.md
      record-level.sh
    )

    for i in "''${examples[@]}"; do
      install -vD "$examples_src/$i" -t $out/share/examples
    done
  '';

  meta = with lib; {
    description = "Power management software for PiSugar boards";
    homepage = "https://github.com/PiSugar/pisugar-power-manager-rs";
    license = licenses.gpl3Only;
    maintainers = with maintainers; [ kazenyuk ];
  };
}
