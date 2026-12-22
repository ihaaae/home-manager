#!/bin/bash
set -eo pipefail
mise=$HOME/.local/bin/mise
if [[ ! -f $mise || ! -x $mise || ! -O $mise || -L $mise ]]; then
  echo 'Install the official mise binary at ~/.local/bin/mise before switching. See machine-setup/README.md.' >&2
  exit 1
fi
if [[ ! -x /usr/bin/gh || ! -x /usr/bin/sqlite3 ]]; then
  echo 'Install GitHub CLI and SQLite with install-gh.sh and install-tools.sh in machine-setup before switching.' >&2
  exit 1
fi
# Ignore the old Nix profile and check Ubuntu's active ctags alternative.
if [[ ! -x /usr/bin/git || ! -x /usr/bin/shellcheck || ! -x /usr/bin/ctags ||
      ! /usr/bin/ctags -ef /usr/bin/ctags-universal ]]; then
  echo 'Install git, shellcheck and universal-ctags via APT and select Universal Ctags for /usr/bin/ctags before switching.' >&2
  exit 1
fi
read -r host < /proc/sys/kernel/hostname
host=${host%%.*}
if [[ ${host,,} == pop-os ]]; then
  if [[ ! -x /usr/bin/direnv ]]; then
    echo 'Install direnv via APT before switching.' >&2
    exit 1
  fi
fi
