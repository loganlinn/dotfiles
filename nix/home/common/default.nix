{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ../accounts.nix
    ../age-op.nix
    ../btop.nix
    ../direnv.nix
    ../eza.nix
    ../fzf.nix
    ../git
    ../gpg.nix
    ../nix-path.nix
    ../raycast.nix
    ../readline.nix
    ../ripgrep.nix
    ../secrets.nix
    ../security.nix
    ../src-get
    ../shell
    ../slopcop.nix
    ../uv-tools.nix
    ../wezterm/shell-integration.nix
    ../xdg.nix
    ./darwin.nix
    ./linux.nix
  ];

  home.packages =
    with pkgs;
    [
      as-tree
      bc
      binutils
      bkt
      cmake
      coreutils-full
      curl
      dig
      doggo
      dua
      dust
      duf
      envsubst
      file
      gh
      gawk
      gnugrep
      gnumake
      gnused
      gnutar
      gnutls
      gzip
      inetutils
      just
      lsof
      moreutils
      nix-output-monitor
      pik
      procs
      pstree
      repgrep
      rlwrap
      sd
      sops
      stow
      tre-command
      tree
      # trurl # disabled: 0.16.1 test suite expects lowercase percent-encoding
      # but newer libcurl emits uppercase hex (RFC 3986), so bundled tests fail
      unzip
      wget
      xh
      zip
    ]
    ++ (lib.catAttrs "package" (lib.attrValues config.my.shellScripts));

  home.sessionVariables = config.my.environment.variables;

  home.sessionPath = [
    "$HOME/.local/bin"
    "$HOME/.cargo/bin"
    "$HOME/.local/share/cargo/bin"
    "$HOME/go/bin"
    "${config.my.flakeDirectory}/bin"
  ];

  programs.home-manager.enable = true;
  # Home Manager's manpage build emits an `options.json` derivation that
  # references the nixpkgs source path without proper string context, producing
  # a noisy eval warning. We don't use `home-manager help`, so drop it.
  manual.manpages.enable = false;
  programs.man.enable = true;
  programs.fd.enable = true;
  programs.btop.enable = true;
  programs.direnv.enable = true;
  programs.jq.enable = true;
  programs.eza.enable = !config.programs.lsd.enable;

  my.uvTools = [
    # "vectimus"
  ];

  xdg.enable = true;
}
