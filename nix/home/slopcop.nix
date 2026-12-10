# Opt in per host with `programs.slopcop.enable = true`. Not enabled anywhere.
#
# The package wrapper (nix/pkgs/slopcop) points hosted calls at a dead loopback
# port. There is no environment variable for check mode, so this module writes
# `mode = "ai"` into slopcop's user config.json and skips the hosted static
# check. The file is a read-only store link: `slopcop config set`, `login`, and
# `init` cannot rewrite it.
{
  self',
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  cfg = config.programs.slopcop;
  jsonFormat = pkgs.formats.json {};
  # os.UserConfigDir()/slopcop/config.json: $XDG_CONFIG_HOME or ~/.config on
  # Linux, ~/Library/Application Support on macOS. Each branch is its own mkIf
  # so the attribute path does not depend on `pkgs`, which is derived from
  # `config`.
  settingsFile = jsonFormat.generate "slopcop-config.json" cfg.settings;
in {
  options.programs.slopcop = {
    enable = mkEnableOption "SlopCop, a local change checker with LLM reviewers";

    package = mkOption {
      type = types.package;
      default = self'.packages.slopcop.override {
        inherit (cfg) lockdown serviceUrl extraEnv;
      };
      defaultText = literalExpression ''
        self'.packages.slopcop.override {
          inherit (config.programs.slopcop) lockdown serviceUrl extraEnv;
        }
      '';
      description = ''
        The slopcop package to install. {option}`lockdown`, {option}`serviceUrl`,
        and {option}`extraEnv` only take effect on the default package; a custom
        package is installed as given.
      '';
    };

    lockdown = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Wrap the executable so hosted functionality is disabled: no update
        notice, no self-update, no inherited `SLOPCOP_TOKEN`, and
        `SLOPCOP_SERVICE` set to {option}`serviceUrl`.

        An explicit `--service` flag, `slopcop login`, and an explicit
        `slopcop update` still reach the network. Reviewers still send diffs
        to their model provider unless you select a local one such as ollama.
      '';
    };

    serviceUrl = mkOption {
      type = types.str;
      default = "http://127.0.0.1:1";
      description = ''
        Value baked in as `SLOPCOP_SERVICE` when {option}`lockdown` is on.
        The default is a loopback port nothing listens on, so a call to the
        check service is refused locally. The client allows plain http only
        for loopback, and logins are keyed by origin, so a stored slopcop.com
        login is not sent here. An explicit `--service` flag still wins.
      '';
    };

    extraEnv = mkOption {
      type = types.attrsOf types.str;
      default = {};
      example = {
        SLOPCOP_WORKSPACE = "my-workspace";
      };
      description = ''
        Extra environment variables baked into the wrapper when
        {option}`lockdown` is on. Do not set `CI`: slopcop treats it as
        static mode.
      '';
    };

    settings = mkOption {
      inherit (jsonFormat) type;
      default = {};
      example = literalExpression ''
        {
          mode = "ai";
          review.reviewers = ["ollama"];
          review.models.ollama = "qwen3-coder";
        }
      '';
      description = ''
        Contents of slopcop's user `config.json`. `mode = "ai"` runs only the
        local LLM reviewers and never the hosted static check. There is no
        environment variable for mode, so this file is how it is set for every
        invocation. It defaults to `mode = "ai"` at `mkDefault` priority, so a
        partial `settings` keeps it unless you set `mode` yourself (`"static"`
        or `"both"`). The file is a read-only link into the Nix store, so
        commands that rewrite it (`slopcop config set`, `login`, `init`) fail;
        change it here instead.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      home.packages = [cfg.package];
      programs.slopcop.settings.mode = mkDefault "ai";
    }
    (mkIf pkgs.stdenv.hostPlatform.isDarwin {
      home.file."Library/Application Support/slopcop/config.json".source = settingsFile;
    })
    (mkIf (!pkgs.stdenv.hostPlatform.isDarwin) {
      xdg.configFile."slopcop/config.json".source = settingsFile;
    })
  ]);
}
