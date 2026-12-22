{ config, lib, pkgs, ... }:
let
  inherit (config.xdg) cacheHome configHome dataHome stateHome;
  commandPath = builtins.concatStringsSep ":" [
    "${stateHome}/nix/profile/bin"
    "${dataHome}/mise/shims"
    "${config.home.homeDirectory}/.local/bin"
    "/usr/local/sbin" "/usr/local/bin" "/usr/sbin" "/usr/bin" "/sbin" "/bin"
  ];
  paths = {
    LESSHISTFILE = "${stateHome}/lesshst";
    CUDA_CACHE_PATH = "${cacheHome}/nvidia/ComputeCache";
    TRITON_CACHE_DIR = "${cacheHome}/triton";
    npm_config_cache = "${cacheHome}/npm";
    TEXMFVAR = "${cacheHome}/texlive/2025/texmf-var";
    WGETRC = "${configHome}/wget/wgetrc";
  };
in {
  imports = [
    (import ./agents commandPath)
    ./editors.nix
    (import ./shell commandPath)
    ./proxy
  ];

  home.username = "luke";
  home.homeDirectory = "/home/luke";
  home.stateVersion = "26.11";
  programs.home-manager.enable = true;

  nix.assumeXdg = true;
  xdg.configFile."nix/nix.conf".source = ./nix.conf;

  home.packages = [ pkgs.ruff ];
  home.activation.checkSystemTools = lib.hm.dag.entryBefore [ "writeBoundary" ] ''
    /bin/bash ${./activation/check-tools.sh}
  '';
  home.sessionVariables = paths;
  systemd.user.sessionVariables = paths;

  systemd.user.tmpfiles.rules = [ "d %h/.local/state/wget 0700 - - -" ];
  xdg.configFile."wget/wgetrc".text = "hsts-file = ${stateHome}/wget/hsts\n";
  xdg.configFile."git/config".text = ''
    [credential "https://github.com"]
      helper =
      helper = !/usr/bin/gh auth git-credential
    [credential "https://gist.github.com"]
      helper =
      helper = !/usr/bin/gh auth git-credential
    [include]
      path = ${configHome}/git/local.conf
  '';
}
