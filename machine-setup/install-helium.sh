#!/bin/bash
set -euo pipefail
if [[ $# -gt 1 || ( ${1:-check} != check && ${1:-} != apply ) || $(id -un) != luke || $(hostname -s) != pop-os ]]; then
  echo 'Run as luke on pop-os: bash install-helium.sh [check|apply]' >&2
  exit 1
fi
package=helium-bin
key=/usr/share/keyrings/helium.gpg
list=/etc/apt/sources.list.d/helium.list
url=https://pkg.helium.computer/deb
digest=b1d4ab21420c1fd3f4f5e4710b0bf3a47c3e36861a64d1c2486c610914eae413
download_key() {
  curl -qfsSL --proto '=https' --retry 2 https://raw.githubusercontent.com/imputnet/helium-linux/main/pubkey.asc | gpg --dearmor
}
source "$(dirname "$0")/vendor-apt.sh"
/usr/bin/helium --version
