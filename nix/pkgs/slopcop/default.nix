# SlopCop (BrokkAi/slopcop), an AI code review CLI.
#
# `lockdown` (default true) wraps the binary so hosted features stay off:
#   SLOPCOP_NO_UPDATE_NOTICE=1   no release lookup or nag
#   SLOPCOP_NO_AUTO_UPDATE=1     never replaces its own binary
#   SLOPCOP_SERVICE=<serviceUrl> hosted calls go to loopback :1 and are refused
#   unset SLOPCOP_TOKEN          an inherited token is not used
#
# Not locked down, short of a fork: an explicit `--service` flag, `slopcop login`,
# an explicit `slopcop update` (still contacts GitHub releases), and reviewers
# sending diffs to their model provider. Use the ollama reviewer to keep diffs
# on your network. Do not set `CI`: slopcop treats it as static mode.
#
# Bump: change `version`, set `hash` and `vendorHash` to `lib.fakeHash`, build,
# and paste the "got:" hashes. v0.0.46 is commit 832238cb.
{
  lib,
  buildGoModule,
  fetchFromGitHub,
  makeWrapper,
  lockdown ? true,
  # Loopback port 1 refuses immediately and never leaves the machine. The
  # client allows plain http only for loopback, and logins are keyed by origin,
  # so a stored slopcop.com login is not sent here.
  serviceUrl ? "http://127.0.0.1:1",
  # Extra variables baked in only when lockdown is on, e.g.
  # { SLOPCOP_WORKSPACE = "mine"; }.
  extraEnv ? {},
}:
buildGoModule (finalAttrs: {
  pname = "slopcop";
  version = "0.0.46";

  src = fetchFromGitHub {
    owner = "BrokkAi";
    repo = "slopcop";
    # 832238cbe8cafc905a318f30171a05c322d2fb2c
    rev = "v${finalAttrs.version}";
    hash = "sha256-UYaT+3DjELtNHOEIDYOpTczjhWI8sQtXVh1KcfG0Kys=";
  };

  vendorHash = "sha256-tHH/b1e43pIXB3jxRFY5+dQJFv7ZiE34vQWZ6HbegYA=";

  # Same build as upstream .goreleaser.yaml: ./cmd/slopcop, CGO off,
  # version injected into main.version.
  subPackages = ["cmd/slopcop"];
  env.CGO_ENABLED = 0;
  ldflags = [
    "-s"
    "-w"
    "-X main.version=v${finalAttrs.version}"
  ];

  # The suite shells out to git and the network; run it upstream.
  doCheck = false;

  nativeBuildInputs = [makeWrapper];

  postInstall = lib.optionalString lockdown ''
    wrapProgram $out/bin/slopcop \
      ${lib.escapeShellArgs (
      [
        "--set"
        "SLOPCOP_NO_UPDATE_NOTICE"
        "1"
        "--set"
        "SLOPCOP_NO_AUTO_UPDATE"
        "1"
        "--set"
        "SLOPCOP_SERVICE"
        serviceUrl
        "--unset"
        "SLOPCOP_TOKEN"
      ]
      ++ lib.concatLists (lib.mapAttrsToList (name: value: ["--set" name value]) extraEnv)
    )}
  '';

  meta = {
    description = "AI code review CLI";
    homepage = "https://github.com/BrokkAi/slopcop";
    license = lib.licenses.asl20;
    mainProgram = "slopcop";
    platforms = lib.platforms.unix;
  };
})
