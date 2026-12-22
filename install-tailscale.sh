#!/bin/bash
set -eo pipefail
repo=$(dirname "$(realpath "$0")")
source "$repo/activation/host.sh"
if [[ $(dpkg --print-architecture) != amd64 ]]; then
  echo 'This Tailscale package requires amd64.' >&2
  exit 1
fi

version=1.106.6
sha256=b6be8819e3c19ce4eaa9abb0e65a7bf4bd795087232f03499fb1320b09492603
installed=$(dpkg-query -W -f='${db:Status-Status} ${Version}' tailscale 2>/dev/null || true)
if [[ $installed != "installed $version" ]]; then
  if [[ $installed == installed\ * ]] && dpkg --compare-versions "${installed#installed }" gt "$version"; then
    echo "Tailscale is newer than $version. Refusing to downgrade." >&2
    exit 1
  fi
  tmp=$(mktemp -d /tmp/tailscale.XXXXXXXXXX)
  trap 'rm -rf "$tmp"' EXIT
  package="tailscale_${version}_amd64.deb"
  curl -qfsSL --proto '=https' --retry 2 \
    "https://pkgs.tailscale.com/stable/ubuntu/pool/$package" -o "$tmp/$package"
  echo "$sha256  $tmp/$package" | sha256sum -c -
  # Let APT's _apt sandbox read the verified public package even with umask 077.
  chmod 0644 "$tmp/$package"
  chmod 0711 "$tmp"
  sudo apt-get install --no-remove --no-install-recommends "$tmp/$package"
fi

sudo systemctl enable --now tailscaled.service
systemctl is-enabled tailscaled.service
systemctl is-active tailscaled.service
/usr/bin/tailscale version
echo 'For first-time sign-in, run sudo tailscale up. Check the connection with tailscale status.'
