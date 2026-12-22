#!/bin/bash
set -eo pipefail
if [[ $# -gt 1 || ( ${1:-check} != check && $1 != apply ) || $(id -un) != luke ]]; then
  echo 'Run as luke: bash install-tailscale.sh [check|apply]' >&2
  exit 1
fi
bash "$HOME/.config/home-manager/activation/host.sh"
if [[ $(dpkg --print-architecture) != amd64 ]]; then
  echo 'This Tailscale package requires amd64.' >&2
  exit 1
fi

# shellcheck source=/dev/null
. /etc/os-release
suite=${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}
if [[ " $ID ${ID_LIKE:-} " != *' ubuntu '* || ! $suite =~ ^[a-z]+$ ]]; then
  echo 'Cannot determine the Ubuntu base release.' >&2
  exit 1
fi
url=https://pkgs.tailscale.com/stable/ubuntu
key=/usr/share/keyrings/tailscale-archive-keyring.gpg
list=/etc/apt/sources.list.d/tailscale.list
entry="deb [signed-by=$key] $url $suite main"
installed=$(dpkg-query -W -f='${db:Status-Status} ${Version}' tailscale 2>/dev/null || true)
echo "Tailscale: ${installed:-not installed}; APT source: $url $suite"
echo "Boot: $(systemctl is-enabled tailscaled.service || true); now: $(systemctl is-active tailscaled.service || true)"
for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources}; do
  [[ -f $file && $file != "$list" ]] || continue
  if grep -Fq 'pkgs.tailscale.com/' "$file"; then
    echo "Review the existing Tailscale source in $file first." >&2
    exit 1
  fi
done
if [[ -e $list || -L $list ]]; then
  if [[ -L $list || ! -f $list || $(grep -Ev '^[[:space:]]*(#|$)' "$list") != "$entry" ]]; then
    echo "Refusing to replace a different source at $list." >&2
    exit 1
  fi
  echo 'Stable source configured.'
else
  echo 'Stable source not configured.'
fi
if [[ $1 != apply ]]; then
  apt-cache policy tailscale | sed -n '1,8p'
  exit 0
fi

# Verify only the initial trust anchor. APT authenticates package versions via InRelease.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [[ ! -e $key && ! -L $key ]]; then
  curl -qfsSL --proto '=https' --retry 2 "$url/$suite.noarmor.gpg" -o "$tmp/key.gpg"
  echo "3e03dacf222698c60b8e2f990b809ca1b3e104de127767864284e6c228f1fb39  $tmp/key.gpg" | sha256sum -c -
  sudo install -m 0644 "$tmp/key.gpg" "$key"
fi
if [[ ! -e $list ]]; then
  echo "$entry" > "$tmp/tailscale.list"
  sudo install -m 0644 "$tmp/tailscale.list" "$list"
fi
sudo apt-get -o Dir::Etc::sourcelist="$list" -o Dir::Etc::sourceparts=- \
  -o APT::Get::List-Cleanup=false --error-on=any update
apt-cache policy tailscale | sed -n '1,8p'
if [[ $installed == installed\ * ]]; then
  echo 'Use normal system upgrades for Tailscale. Leaving the existing service unchanged.'
  exit 0
fi

sudo apt-get install --no-remove tailscale
sudo systemctl enable --now tailscaled.service
systemctl is-enabled tailscaled.service
systemctl is-active tailscaled.service
/usr/bin/tailscale version
echo 'For first-time sign-in, run sudo tailscale up. Check the connection with tailscale status.'
