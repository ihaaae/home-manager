{ lib, pkgs, wayland ? false, ... }:
let
  emacs = if wayland then pkgs.emacs-pgtk else pkgs.emacs;
  editor = { EDITOR = "emacs"; VISUAL = "emacs"; };
in {
  home.sessionVariables = editor;
  systemd.user.sessionVariables = editor;
  programs.emacs = {
    enable = true;
    package = emacs.override { withNativeCompilation = false; };
  };
  # Fetch before linkGeneration removes the old managed files. A failed clone
  # must leave the working configuration in place.
  home.activation.cloneEmacs = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    emacsDir="$HOME/.emacs.d"
    emacsClone=
    if [[ ! -v DRY_RUN && ! -L "$emacsDir" && ! -e "$emacsDir/.git" ]] &&
       [[ ! -e "$emacsDir" || ( -v oldGenPath && -L "$oldGenPath/home-files/.emacs.d/init.el" ) ]]; then
      emacsClone=$(mktemp -d "$HOME/.emacs-clone.XXXXXXXX")
      if ! ${pkgs.git}/bin/git clone https://github.com/ihaaae/emacs.d "$emacsClone"; then
        rm -rf "$emacsClone"
        exit 1
      fi
    fi
  '';
  home.activation.installEmacsConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if [[ -n "$emacsClone" ]]; then
      # Preserve installed packages, Customize settings and any local files.
      run mkdir -p "$emacsDir"
      run cp -R --update=none "$emacsClone/." "$emacsDir/"
      run rm -rf "$emacsClone"
    fi
  '';

  systemd.user.tmpfiles.rules = [ "d %h/.local/state/vim 0700 - - -" ];
  xdg.configFile."vim/vimrc".text = ''
    source $VIMRUNTIME/defaults.vim
    set viminfofile=~/.local/state/vim/viminfo
  '';
}
