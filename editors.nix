{ lib, pkgs, isNixOS ? false, ... }:
let
  editor = {
    EDITOR = "zeditor --wait";
    VISUAL = "zeditor --wait";
  };
  ioskeleyMono = pkgs.ioskeley-mono.standard;
in
{
  programs.zed-editor = {
    enable = true;
    package = lib.mkIf isNixOS null;
    defaultEditor = !isNixOS;
    userSettings = {
      buffer_font_family = "Ioskeley Mono";
      terminal.font_family = "Ioskeley Mono";
    };
  };
  home.sessionVariables = lib.mkIf isNixOS editor;
  systemd.user.sessionVariables = lib.mkIf isNixOS editor;

  home.file = lib.mkIf (!isNixOS) {
    ".local/share/fonts/ioskeley-mono" = {
      source = "${ioskeleyMono}/share/fonts/truetype";
      recursive = true;
    };
  };
  home.activation.ioskeleyMonoFontCache = lib.mkIf (!isNixOS) (
    lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${pkgs.fontconfig}/bin/fc-cache -f "$HOME/.local/share/fonts/ioskeley-mono"
    ''
  );

  systemd.user.tmpfiles.rules = [ "d %h/.local/state/vim 0700 - - -" ];
  xdg.configFile."vim/vimrc".text = ''
    source $VIMRUNTIME/defaults.vim
    set viminfofile=~/.local/state/vim/viminfo
  '';
}
