commandPath:
{ config, pkgs, ... }:
let
  inherit (config.xdg) configHome dataHome stateHome;
  shell = pkgs.replaceVars ./shell.sh { inherit commandPath; };
  paths = {
    ATUIN_HOME = "${dataHome}/atuin";
    ATUIN_CONFIG_DIR = "${configHome}/atuin";
  };
in {
  imports = [ (import ./zsh.nix shell) ./tools.nix ];
  home.sessionVariables = paths;
  systemd.user.sessionVariables = paths;
  systemd.user.tmpfiles.rules = [
    "d %h/.local/state/atuin/logs 0700 - - -"
    "d %h/.local/state/bash 0700 - - -"
  ];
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
}
