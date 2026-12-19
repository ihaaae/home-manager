{ config, pkgs, emacs-config, ... }:
let
  inherit (config.xdg) cacheHome configHome dataHome stateHome;
  commandPath = builtins.concatStringsSep ":" [
    "${stateHome}/nix/profile/bin"
    "${dataHome}/mise/shims"
    "${config.home.homeDirectory}/.local/bin"
    "/usr/local/sbin" "/usr/local/bin" "/usr/sbin" "/usr/bin" "/sbin" "/bin"
  ];
  shell = pkgs.replaceVars ./shell.sh { inherit commandPath; };
  paths = {
    EDITOR = "emacs";
    VISUAL = "emacs";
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
  imports = [ (import ./agents.nix commandPath) (import ./zsh.nix shell) ./sing-box.nix ./tools.nix ];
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

  home.packages = with pkgs; [ gh git sqlite ruff shellcheck ];
  programs.emacs = {
    enable = true;
    package = pkgs.emacs.override { withNativeCompilation = false; };
  };
  home.file.".emacs.d" = {
    # load-file-name follows symlinks into the read-only store. Keep package
    # state under ~/.emacs.d and load package.el even on the first startup.
    source = pkgs.runCommand "emacs-config" { } ''
      cp -r ${emacs-config} "$out"
      chmod u+w "$out"
      substituteInPlace "$out/init.el" \
        --replace-fail '(setq user-init-file (or load-file-name (buffer-file-name)))' \
          '(setq user-init-file (expand-file-name "init.el" user-emacs-directory))' \
        --replace-fail "(require-init 'init-elpa)" "(require 'package) (require-init 'init-elpa)"
    '';
    recursive = true;
  };
  home.file.".profile".source = shell;
  home.file.".bashrc".source = shell;
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
  programs.atuin = {
    enable = true;
    flags = [ "--disable-up-arrow" "--disable-ai" ];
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
