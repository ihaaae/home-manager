#!/bin/bash
set -euo pipefail
if [[ $# -gt 1 || ( ${1:-check} != check && ${1:-} != apply ) || $(id -un) != luke ]]; then
  echo 'Run as luke: bash install-gh.sh [check|apply]' >&2
  exit 1
fi
bash "$HOME/.config/home-manager/activation/host.sh"
package=gh
key=/usr/share/keyrings/githubcli-archive-keyring.gpg
list=/etc/apt/sources.list.d/github-cli.list
url=https://cli.github.com/packages
digest=6084d5d7bd8e288441e0e94fc6275570895da18e6751f70f057485dc2d1a811b
download_key() {
  curl -qfsSL --proto '=https' --retry 2 "$url/githubcli-archive-keyring.gpg"
}
source "$(dirname "$0")/vendor-apt.sh"
/usr/bin/gh --version
