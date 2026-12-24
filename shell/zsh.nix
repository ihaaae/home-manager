{ shell, isNixOS ? false }:
{ config, lib, pkgs, ... }:
{
  programs.zsh = {
    enable = true;
    # Ubuntu hosts use their system Zsh; NixOS installs Zsh with the user profile.
    package = if isNixOS then pkgs.zsh else null;
    dotDir = "${config.xdg.configHome}/zsh";
    envExtra = ''
      source ${shell}
      # Ubuntu's global zshrc otherwise runs compinit before Home Manager.
      skip_global_compinit=1
    '';
    completionInit = ''
      [[ -d "${config.xdg.cacheHome}/zsh" ]] || mkdir -p -m 700 "${config.xdg.cacheHome}/zsh"
      autoload -U compinit && compinit -d "${config.xdg.cacheHome}/zsh/zcompdump-$ZSH_VERSION"
    '';
    history.path = "${config.xdg.stateHome}/zsh/history";
    defaultKeymap = "emacs";
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    initContent = lib.mkOrder 950 ''
      PROMPT='%n@%m:%~%# '
      eval "$(mise activate zsh)"

      # mise prepends its shims on activation and when it refreshes PATH.
      _hm_venv_first() {
        if [[ -n $VIRTUAL_ENV && $path[1] != "$VIRTUAL_ENV/bin" ]]; then
          path=("$VIRTUAL_ENV/bin" "''${path[@]}")
        fi
      }
      _hm_venv_first
      add-zsh-hook chpwd _hm_venv_first
      add-zsh-hook precmd _hm_venv_first
    '';
  };
  systemd.user.tmpfiles.rules = [
    "d %h/.local/state/zsh 0700 - - -"
  ];
}
