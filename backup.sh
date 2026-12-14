#!/bin/bash
set -euo pipefail
umask 077
identity=$HOME/.config/age/home.key
recipient=$(age-keygen -y "$identity")
dest=$HOME/.local/share/archives
mkdir -p "$dest"
stage=$(mktemp -d "${XDG_RUNTIME_DIR:?}/home-backup.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT

for file in .config/sing-box/{config.json,subscription} .ssh/authorized_keys \
    .config/amp/settings.json .pi/agent/{settings,models}.json .local/share/atuin/data/key; do
  mkdir -p "$stage/${file%/*}"
  install -m600 "$HOME/$file" "$stage/$file"
done
for db in history records meta; do
  path=.local/share/atuin/data/$db.db
  sqlite3 -readonly "$HOME/$path" ".backup '$stage/$path'"
done

out=$dest/home-$(date -u +%Y%m%dT%H%M%SZ).tar.age
tar -C "$stage" -cf - .config .ssh .pi .local | age -r "$recipient" -o "$stage/archive.age.tmp"
age -d -i "$identity" "$stage/archive.age.tmp" | tar -C "$stage" --compare -f -
mv "$stage/archive.age.tmp" "$out"
echo "$out"
