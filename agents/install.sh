#!/bin/bash
set -euo pipefail
bin=$HOME/.local/bin
amp=$HOME/.amp/bin/amp
if [[ -L $amp || ( -e $bin/amp && ! $bin/amp -ef $amp ) ]]; then
  echo 'Unexpected Amp installation. Check the executable paths before switching.' >&2
  exit 1
fi

# Bootstrap a verified official binary once. Amp owns all subsequent updates.
if [[ ! -e $amp ]]; then
  mkdir -p "$HOME/.amp/bin"
  tmp=$(mktemp "$HOME/.amp/bin/amp.XXXXXXXX")
  trap 'rm -f "$tmp"' EXIT
  curl -qfsSL --proto '=https' --retry 2 https://static.ampcode.com/cli/0.0.1797321638-gbd5d08/amp-linux-x64 -o "$tmp"
  echo "31415a4f6c0cbe7dca64354f05522fd3394aa146bf2d7e26af76abff0cbc5275  $tmp" | sha256sum -c -
  chmod 755 "$tmp"
  mv -nT "$tmp" "$amp"
fi
if [[ ! -e $bin/amp ]]; then
  mkdir -p "$bin"
  ln -s "$amp" "$bin/amp"
fi
"$bin/amp" --version
"$bin/rex" version
"$bin/pi" --version
