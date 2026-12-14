#!/bin/bash
set -euo pipefail
src=$(dirname "$(realpath "$0")")
bin=$HOME/.local/bin
units=$HOME/.config/systemd/user
mkdir -p "$bin" "$HOME/.amp/bin" "$HOME/.local/lib" "$units"
tmp=$(mktemp -d "$HOME/.local/lib/agents.XXXXXXXX")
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
if [[ ! -e $bin/pi ]]; then
  cp -r "$src/pi" "$tmp/pi"
  npm ci --prefix "$tmp/pi" --ignore-scripts --no-audit --no-fund
  "$tmp/pi/node_modules/.bin/pi" --version
  mv -T "$tmp/pi" "$HOME/.local/lib/pi"
  ln -s ../lib/pi/node_modules/.bin/pi "$bin/pi"
fi

# On a replacement host, log in and verify the tailnet before enabling remote access.
for unit in amp-runner.service rex.service; do
  if [[ ! -e $units/$unit ]]; then
    install -m644 "$src/$unit" "$units/$unit"
  fi
done
