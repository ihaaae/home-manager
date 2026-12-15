{ config, pkgs, ... }:
let
  runnerPath = ''
    [Service]
    Environment=PATH=%h/.local/state/nix/profile/bin:%h/.local/bin:%h/.amp/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
  '';
  inherit (config.xdg) cacheHome configHome dataHome stateHome;
  paths = {
    ATUIN_HOME = "${dataHome}/atuin";
    ATUIN_CONFIG_DIR = "${configHome}/atuin";
    LESSHISTFILE = "${stateHome}/lesshst";
    CUDA_CACHE_PATH = "${cacheHome}/nvidia/ComputeCache";
    TRITON_CACHE_DIR = "${cacheHome}/triton";
    npm_config_cache = "${cacheHome}/npm";
    TEXMFVAR = "${cacheHome}/texlive/2025/texmf-var";
    WGETRC = "${configHome}/wget/wgetrc";
  };
in {
  imports = [ ./sing-box.nix ./tools.nix ];
  xdg.configFile."systemd/user/amp-runner.service.d/nix.conf".text = runnerPath;
  xdg.configFile."systemd/user/amp-runner-home.service.d/nix.conf".text = runnerPath;
  systemd.user.tmpfiles.rules = [
    "d %h/.local/state/atuin/logs 0700 - - -"
    "d %h/.local/state/bash 0700 - - -"
    "d %h/.local/state/vim 0700 - - -"
    "d %h/.local/state/wget 0700 - - -"
  ];
  home.username = "luke";
  home.homeDirectory = "/home/luke";
  home.stateVersion = "26.11";
  programs.home-manager.enable = true;

  nix.assumeXdg = true;
  xdg.configFile."nix/nix.conf".source = ./nix.conf;

  home.packages = with pkgs; [ gh git age sqlite ruff shellcheck ];
  home.file.".profile".source = ./shell.sh;
  home.file.".bashrc".source = ./shell.sh;
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
  programs.atuin = {
    enable = true;
    settings = {
      auto_sync = false;
      update_check = false;
      secrets_filter = true;
      search_mode = "fuzzy";
      filter_mode = "global";
      bind_ctrl_r = true;
      bind_up_arrow = false;
      bind_ai_resume = false;
      enter_accept = false;
      daemon = { enabled = false; autostart = false; };
      ai.enabled = false;
      logs.dir = "${stateHome}/atuin/logs";
    };
  };

  home.sessionVariables = paths;
  systemd.user.sessionVariables = paths;
  xdg.configFile."wget/wgetrc".text = "hsts-file = ${stateHome}/wget/hsts\n";
  xdg.configFile."git/config".text = ''
    [credential "https://github.com"]
      helper =
      helper = !${pkgs.gh}/bin/gh auth git-credential
    [credential "https://gist.github.com"]
      helper =
      helper = !${pkgs.gh}/bin/gh auth git-credential
    [include]
      path = ${configHome}/git/local.conf
  '';
  xdg.configFile."vim/vimrc".text = ''
    source $VIMRUNTIME/defaults.vim
    set viminfofile=~/.local/state/vim/viminfo
  '';
}
