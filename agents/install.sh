#!/bin/bash
set -euo pipefail
bin=$HOME/.local/bin
mkdir -p "$bin" "$HOME/.amp/bin" "$HOME/.local/opt"
tmp=$(mktemp -d "$HOME/.local/opt/agents.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

fetch() {
  curl -qfsSL --proto '=https' --retry 2 "$1" -o "$tmp/$2"
  echo "$3  $tmp/$2" | sha256sum -c -
}

if [[ ! -e $HOME/.amp/bin/amp ]]; then
  fetch https://static.ampcode.com/cli/0.0.1797249645-g0a715d/amp-linux-x64 amp \
    a845360757e78c600c677325b4c97ba86e989fd99436ad2e72cf3d6619ea99cf
  install -m755 "$tmp/amp" "$HOME/.amp/bin/amp"
fi
if [[ ! -e $bin/amp ]]; then
  ln -s "$HOME/.amp/bin/amp" "$bin/amp"
fi
if [[ ! -e $bin/rex ]]; then
  fetch https://blob.superlogical.com/download/rex/snapshot/a3e1494fc8a6144a799c52899f0537744f54f0e9/rex-linux-amd64.tar.gz rex.tar.gz \
    19aa96d0c1c1ce4320188983ef4f95c90110e75eb61856f92e536518de266f79
  tar -xzf "$tmp/rex.tar.gz" -C "$tmp" rex
  install -m755 "$tmp/rex" "$bin/rex"
fi
if [[ ! -e $bin/pi && ! -L $bin/pi ]]; then
  version=1.10.0
  if [[ ! -x $HOME/.local/opt/pi-$version/pi ]]; then
    fetch "https://github.com/earendil-works/pi/releases/download/v$version/pi-linux-x64.tar.gz" pi.tar.gz \
      9d3ab63c88f9974b74526b206592f50b2ef6e5858a5016d174a0234b28a6bd82
    tar -xzf "$tmp/pi.tar.gz" -C "$tmp" pi
    "$tmp/pi/pi" --version
    mv -T "$tmp/pi" "$HOME/.local/opt/pi-$version"
  fi
  ln -s "../opt/pi-$version/pi" "$bin/pi"
fi
