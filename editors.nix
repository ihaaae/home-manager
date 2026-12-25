{ config, lib, pkgs, isNixOS ? false, ... }:
let
  editor = {
    EDITOR = "zeditor --wait";
    VISUAL = "zeditor --wait";
  };
  ioskeleyMono = pkgs.ioskeley-mono.standard;
  nex = pkgs.callPackage ./pkgs/nex.nix { };
  nexSettings = builtins.toJSON {
    fontFamily = "Ioskeley Mono";
    revision = 9;
  };
  nexStorageRecord = builtins.toJSON [ "set" "nex.settings.v1" nexSettings ];
in
{
  home.packages = [ nex ];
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

  # Seed Nex's append-only settings log once so its first launch uses
  # Ioskeley Mono. Changes made later in Nex's Settings window stay in that
  # file and are not overwritten by later Home Manager activations.
  home.activation.nexSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    nexDir="${config.xdg.dataHome}/com.huacnlee.nex"
    nexLog="$nexDir/storage.log"
    if [[ ! -e "$nexLog" ]]; then
      run ${pkgs.coreutils}/bin/install -d -m 700 "$nexDir"
      run ${pkgs.bash}/bin/bash -c 'umask 077; printf "%s\n" "$1" > "$2"' _ ${lib.escapeShellArg nexStorageRecord} "$nexLog"
    fi
  '';

  systemd.user.tmpfiles.rules = [ "d %h/.local/state/vim 0700 - - -" ];
  xdg.configFile."vim/vimrc".text = ''
    source $VIMRUNTIME/defaults.vim
    set viminfofile=~/.local/state/vim/viminfo
  '';
}
