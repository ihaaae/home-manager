{ pkgs, ... }:

{
  imports = [ ./sing-box.nix ];
  systemd.user.tmpfiles.rules = [
    "d %h/.local/state/bash 0700 - - -"
    "d %h/.local/state/vim 0700 - - -"
  ];
  home.username = "luke";
  home.homeDirectory = "/home/luke";
  home.stateVersion = "26.11";
  programs.home-manager.enable = true;

  nix.assumeXdg = true;
  xdg.configFile."nix/nix.conf".source = ./nix.conf;

  # uv manages project interpreters, virtual environments and dependencies.
  home.packages = with pkgs; [ nodejs_22 uv gh git age sqlite ];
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
    };
  };

  # The running Amp service uses ~/.local/bin without reading shell profiles.
  home.file.".local/bin/uv".source = "${pkgs.uv}/bin/uv";
  home.file.".local/bin/uvx".source = "${pkgs.uv}/bin/uvx";
  xdg.configFile."systemd/user/amp-runner.service.d/nix.conf".text = ''
    [Service]
    Environment=PATH=%h/.local/state/nix/profile/bin:%h/.local/bin:%h/.amp/bin:/usr/local/bin:/usr/bin:/bin
  '';

  home.file.".profile".source = ./shell.sh;
  home.file.".bashrc".source = ./shell.sh;
  home.sessionVariables = {
    ATUIN_HOME = "$HOME/.local/share/atuin";
    ATUIN_CONFIG_DIR = "$HOME/.config/atuin";
    LESSHISTFILE = "$HOME/.local/state/lesshst";
    CUDA_CACHE_PATH = "$HOME/.cache/nvidia/ComputeCache";
  };
  xdg.configFile."vim/vimrc".text = ''
    source $VIMRUNTIME/defaults.vim
    set viminfofile=~/.local/state/vim/viminfo
  '';
  xdg.configFile."git/config".text = ''
    [credential "https://github.com"]
      helper =
      helper = !${pkgs.gh}/bin/gh auth git-credential
    [credential "https://gist.github.com"]
      helper =
      helper = !${pkgs.gh}/bin/gh auth git-credential
  '';
}
