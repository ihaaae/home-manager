#!/bin/bash
set -eo pipefail
repo=$(dirname "$(realpath "$0")")
if [[ $HOME != /home/luke || $(id -un) != luke || $(uname -m) != x86_64 ]]; then
  echo 'This configuration targets luke on x86_64 Linux with HOME=/home/luke.' >&2
  exit 1
fi
source "$repo/activation/host.sh"
profile=$HOME/.local/state/nix/profile
if [[ ! -x $profile/bin/nix ]]; then
  if [[ ! -O /nix || ! -w /nix || -e /nix/store ]]; then
    echo 'Ask the administrator to prepare an empty /nix owned by luke for single-user Nix.' >&2
    exit 1
  fi
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -qfsS https://releases.nixos.org/nix/nix-2.36.1/install -o "$installer"
  echo "70747cfedea7aa9306e0aed7344736d95602c7c85578a2d4b5f23e9a3f1bcd36  $installer" | sha256sum -c -
  NIX_CONFIG=$(cat "$repo/nix.conf")
  export NIX_CONFIG
  legacy=$HOME/.nix-profile
  had_legacy=false
  if [[ -e $legacy || -L $legacy ]]; then had_legacy=true; fi
  sh "$installer" --no-daemon --no-modify-profile --no-channel-add

  # The single-user installer can add a legacy alias even in XDG mode.
  if [[ $had_legacy == false && -L $legacy && -x $profile/bin/nix &&
        $(readlink "$profile") == profiles/profile &&
        $(readlink "$legacy") == "$HOME/.local/state/nix/profiles/profile" &&
        $legacy -ef $profile ]]; then
    unlink "$legacy"
  fi
fi
HOME_MANAGER_BACKUP_EXT=before-home-manager bash "$repo/switch.sh"
for key in user.name user.email; do
  if ! git config --file "$HOME/.config/git/local.conf" --get "$key" 2>/dev/null | grep -q '[^[:space:]]'; then
    echo "Missing $key in ~/.config/git/local.conf. Set it before committing." >&2
  fi
done
