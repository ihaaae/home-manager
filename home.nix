{ config, lib, pkgs, isNixOS ? false, ... }:
let
  inherit (config.xdg) cacheHome configHome dataHome stateHome;
  commandPath = builtins.concatStringsSep ":" (
    [
      "${stateHome}/nix/profile/bin"
      "${dataHome}/mise/shims"
      "${config.home.homeDirectory}/.local/bin"
    ]
    ++ lib.optionals (!isNixOS) [
      "/usr/local/sbin" "/usr/local/bin" "/usr/sbin" "/usr/bin" "/sbin" "/bin"
    ]
  );
  paths = {
    LESSHISTFILE = "${stateHome}/lesshst";
    CUDA_CACHE_PATH = "${cacheHome}/nvidia/ComputeCache";
    TRITON_CACHE_DIR = "${cacheHome}/triton";
    npm_config_cache = "${cacheHome}/npm";
    TEXMFVAR = "${cacheHome}/texlive/2025/texmf-var";
    WGETRC = "${configHome}/wget/wgetrc";
  };
  gh = if isNixOS then "${pkgs.gh}/bin/gh" else "/usr/bin/gh";
in {
  imports = [
    (import ./agents commandPath)
    ./editors.nix
    (import ./shell commandPath)
    ./proxy
  ];

  home.username = lib.mkDefault "luke";
  home.homeDirectory = lib.mkDefault "/home/luke";
  home.stateVersion = lib.mkDefault "26.11";

  home.packages = [ pkgs.ruff ] ++ lib.optional isNixOS pkgs.gh;
  home.sessionVariables = paths;
  systemd.user.sessionVariables = paths;

  systemd.user.tmpfiles.rules = [ "d %h/.local/state/wget 0700 - - -" ];
  xdg.configFile."wget/wgetrc".text = "hsts-file = ${stateHome}/wget/hsts\n";
  xdg.configFile."git/config".text = ''
    [credential "https://github.com"]
      helper =
      helper = !${gh} auth git-credential
    [credential "https://gist.github.com"]
      helper =
      helper = !${gh} auth git-credential
    [include]
      path = ${configHome}/git/local.conf
  '';
}
