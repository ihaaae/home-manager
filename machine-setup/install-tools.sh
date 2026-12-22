#!/bin/bash
set -eo pipefail
if [[ $# -gt 1 || ( ${1:-check} != check && $1 != apply ) || $(id -un) != luke ]]; then
  echo 'Run as luke: bash install-tools.sh [check|apply]' >&2
  exit 1
fi
# shellcheck source=/dev/null
source "$HOME/.config/home-manager/activation/host.sh"

# Only fill gaps. Leave upgrades and the manual/automatic flag of existing packages to APT.
packages=(git shellcheck universal-ctags sqlite3)
if [[ ${host:?} == pop-os ]]; then
  # Flypy uses Lua, which librime only recommends.
  packages+=(direnv fcitx5 fcitx5-frontend-all fcitx5-config-qt fcitx5-rime librime-plugin-lua)
fi
missing=()
for package in "${packages[@]}"; do
  if [[ $(dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null) != installed ]]; then
    missing+=("$package")
  fi
done
if (( ${#missing[@]} == 0 )); then
  echo "Already installed: ${packages[*]}"
elif [[ $1 == apply ]]; then
  sudo apt-get install --no-upgrade --no-remove --no-install-recommends "${missing[@]}"
else
  apt-get -s install --no-upgrade --no-remove --no-install-recommends "${missing[@]}"
fi
