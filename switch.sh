#!/bin/bash
set -eo pipefail
repo=$(dirname "$(realpath "$0")")
source "$repo/activation/host.sh"
NIX_CONFIG=$(cat "$repo/nix.conf")
export NIX_CONFIG
. "$HOME/.local/state/nix/profile/etc/profile.d/nix.sh"
generation=$(nix build --no-write-lock-file --no-link --print-out-paths \
  "$repo#homeConfigurations.\"luke@$host\".activationPackage")

# Keep activation and its logs independent of the terminal or runner it may stop.
echo 'Activation log: journalctl --user -u home-manager-activate.service -e'
exec systemd-run --user --unit=home-manager-activate --wait --collect \
  --setenv=NIX_CONFIG --setenv="HOME_MANAGER_BACKUP_EXT=${HOME_MANAGER_BACKUP_EXT:-}" \
  /bin/bash "$repo/activation/activate.sh" "$generation"
