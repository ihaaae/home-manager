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

replace_binary() {
  if [[ -e $2 || -L $2 ]]; then
    cp -Pp "$2" "$tmp/previous"
    mv -T "$tmp/previous" "$2.previous"
  fi
  mv -T "$1" "$2"
}

# Runner updates itself between deployments. Never roll back a newer Amp.
amp=$HOME/.amp/bin/amp
minimum=0.0.1797321638-gbd5d08
if [[ -L $amp || -L $bin/rex || ( -e $bin/amp && ! $bin/amp -ef $amp ) ]]; then
  echo 'Unexpected Amp or REX installation. Check the executable paths before switching.' >&2
  exit 1
fi
installed=0
if [[ -e $amp ]]; then
  release=$("$amp" --version)
  [[ $release =~ ^0\.0\.([0-9]+)- ]] || { echo 'Unknown Amp version format.' >&2; exit 1; }
  installed=${BASH_REMATCH[1]}
fi
build=${minimum#0.0.}
if (( installed < ${build%%-*} )); then
  fetch "https://static.ampcode.com/cli/$minimum/amp-linux-x64" amp \
    31415a4f6c0cbe7dca64354f05522fd3394aa146bf2d7e26af76abff0cbc5275
  chmod 755 "$tmp/amp"
  replace_binary "$tmp/amp" "$amp"
fi
if [[ ! -e $bin/amp ]]; then
  ln -s "$amp" "$bin/amp"
fi
revision=a3e1494fc8a6144a799c52899f0537744f54f0e9
if [[ ! -e $bin/rex ]] || ! "$bin/rex" version | grep -Fx "commit: $revision" >/dev/null; then
  fetch "https://blob.superlogical.com/download/rex/snapshot/$revision/rex-linux-amd64.tar.gz" rex.tar.gz \
    19aa96d0c1c1ce4320188983ef4f95c90110e75eb61856f92e536518de266f79
  tar -xzf "$tmp/rex.tar.gz" -C "$tmp" rex
  "$tmp/rex" version | grep -Fx "commit: $revision" >/dev/null
  replace_binary "$tmp/rex" "$bin/rex"
fi
version=1.10.0
dest=$HOME/.local/opt/pi-$version
if [[ ! -d $dest ]]; then
  fetch "https://github.com/earendil-works/pi/releases/download/v$version/pi-linux-x64.tar.gz" pi.tar.gz \
    9d3ab63c88f9974b74526b206592f50b2ef6e5858a5016d174a0234b28a6bd82
  tar -xzf "$tmp/pi.tar.gz" -C "$tmp" pi
  [[ $("$tmp/pi/pi" --version) == "$version" ]]
  mv -T "$tmp/pi" "$dest"
fi
[[ $("$dest/pi" --version) == "$version" ]] || { echo 'Unexpected Pi version.' >&2; exit 1; }
if [[ ! $bin/pi -ef $dest/pi ]]; then
  ln -s "../opt/pi-$version/pi" "$tmp/pi-link"
  replace_binary "$tmp/pi-link" "$bin/pi"
fi
