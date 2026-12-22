#!/bin/bash
set -eo pipefail
repo=$(dirname "$(realpath "$0")")
if [[ $# != 1 || ( $1 != check && $1 != apply ) ]]; then
  echo 'Usage: bash adopt.sh check|apply' >&2
  exit 1
fi
if [[ $HOME != /home/luke || $(id -un) != luke || $(uname -m) != x86_64 ]]; then
  echo 'This configuration targets luke on x86_64 Linux with HOME=/home/luke.' >&2
  exit 1
fi
source "$repo/activation/host.sh"
bash "$repo/activation/check-tools.sh"
for generation in "$HOME/.local/state/nix/profiles/home-manager" "$HOME/.local/state/home-manager/gcroots/current-home"; do
  if [[ -e $generation || -L $generation ]]; then
    echo 'Home Manager already has a generation. Inspect the activation log and use switch.sh for updates.'
    [[ $1 == check && -x $HOME/.local/state/nix/profile/bin/nix ]] && exit 0
    exit 1
  fi
done
for file in .profile .bashrc .zshenv .config/zsh/{.zshenv,.zshrc} .config/git/config .config/systemd/user/{amp-runner,rex}.service; do
  if [[ -e $HOME/$file || -L $HOME/$file ]]; then
    echo "Review existing $file before adoption."
    if [[ -e $HOME/$file.before-home-manager || -L $HOME/$file.before-home-manager ]]; then
      echo "Preserve and reconcile $file.before-home-manager first." >&2
      exit 1
    fi
  fi
done
for key in user.name user.email; do
  if ! git config --file "$HOME/.config/git/local.conf" --get "$key" 2>/dev/null | grep -q '[^[:space:]]'; then
    echo "Missing $key in ~/.config/git/local.conf. Set it before committing." >&2
  fi
done
if [[ $1 == apply ]]; then
  HOME_MANAGER_BACKUP_EXT=before-home-manager bash "$repo/switch.sh"
fi
