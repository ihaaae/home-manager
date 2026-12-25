{ lib, isNixOS ? false, ... }:
let
  editor = {
    EDITOR = "zeditor --wait";
    VISUAL = "zeditor --wait";
  };
in
{
  programs.zed-editor = lib.mkIf (!isNixOS) {
    enable = true;
    defaultEditor = true;
  };
  home.sessionVariables = lib.mkIf isNixOS editor;
  systemd.user.sessionVariables = lib.mkIf isNixOS editor;

  systemd.user.tmpfiles.rules = [ "d %h/.local/state/vim 0700 - - -" ];
  xdg.configFile."vim/vimrc".text = ''
    source $VIMRUNTIME/defaults.vim
    set viminfofile=~/.local/state/vim/viminfo
  '';
}
