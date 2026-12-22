#!/bin/bash
set -eo pipefail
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
