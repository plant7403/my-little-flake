{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:
buildGoModule rec {
  pname = "beadstui";
  ver = "0.1.2";
  version = ver;

  src = fetchFromGitHub {
    owner = "seanmartinsmith";
    repo = "beadstui";
    rev = "v${ver}";
    hash = "sha256-7FXyBhvVS/qEfL8C4NsyLPnAKrA1ofbFf8V/Nxz4vCg=";
  };

  vendorHash = null;

  subPackages = [ "cmd/bt" ];

  ldflags = [
    "-s"
    "-w"
    "-X github.com/seanmartinsmith/beadstui/pkg/version.version=${ver}"
  ];

  doCheck = false;

  meta = with lib; {
    description = "TUI for the beads issue tracker";
    homepage = "https://github.com/seanmartinsmith/beadstui";
    license = licenses.mit;
    mainProgram = "bt";
    platforms = platforms.linux;
  };
}
