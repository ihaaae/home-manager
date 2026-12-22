#!/bin/bash
set -eo pipefail
repo=$HOME/.config/home-manager
die() { echo "$*" >&2; exit 1; }
case ${1:-check} in
  check|apply) ;;
  *) die 'Usage: bash bootstrap.sh [check|apply]' ;;
esac
(( $# <= 1 )) || die 'Expected only check or apply.'
if [[ $HOME != /home/luke || $(id -un) != luke || $(uname -m) != x86_64 ]]; then
  echo 'This configuration targets luke on x86_64 Linux with HOME=/home/luke.' >&2
  exit 1
fi
# shellcheck source=/dev/null
. /etc/os-release
[[ " $ID ${ID_LIKE:-} " == *' ubuntu '* ]] || die 'Expected Ubuntu or an Ubuntu derivative.'
for cmd in git curl tar xz ss systemctl systemd-run sha256sum; do
  command -v "$cmd" >/dev/null || die "Missing prerequisite: $cmd"
done
[[ -s /etc/ssl/certs/ca-certificates.crt ]] || die 'Install ca-certificates first.'
systemctl --user show-environment >/dev/null || die 'Log in with a systemd user session first.'
[[ -d $repo/.git || -f $repo/.git ]] || die "Check out home-manager at $repo first."
for file in adopt.sh nix.conf flake.nix flake.lock switch.sh activation/{host,check-tools,activate}.sh agents/install.sh; do
  [[ -r $repo/$file ]] || die "Incompatible home-manager checkout: missing $file"
done
bash "$repo/activation/host.sh"
git -C "$repo" rev-parse --verify HEAD
git --no-optional-locks -C "$repo" status --short
NIX_CONFIG=$(cat "$repo/nix.conf")
export NIX_CONFIG
profile=$HOME/.local/state/nix/profile
verify_profile() {
  [[ -x $profile/bin/nix && -r $profile/etc/profile.d/nix.sh && -d /nix/store && -O /nix && ! -L /nix ]] ||
    die 'Incomplete or unfamiliar Nix installation. Inspect the profile and /nix without changing ownership.'
  "$profile/bin/nix" --version
}
if [[ -e $profile || -L $profile ]]; then
  verify_profile
else
  if [[ -e $HOME/.local/state/nix/profiles || -L $HOME/.local/state/nix/profiles ]]; then
    die 'Existing Nix profiles without the expected profile link. Inspect them before installing.'
  fi
  [[ -d /nix && ! -L /nix && -O /nix && -r /nix && -w /nix && -x /nix ]] ||
    die 'Ask the administrator for an empty /nix owned by luke. Never take over an existing installation.'
  entry=$(find /nix -mindepth 1 -maxdepth 1 -print -quit)
  [[ -z $entry ]] || die '/nix is not empty. Inspect the existing installation first.'
  bash "$repo/adopt.sh" check
  echo 'Plan: install single-user Nix 2.36.1.'
  [[ $1 == apply ]] || exit 0
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -qfsS https://releases.nixos.org/nix/nix-2.36.1/install -o "$installer"
  echo "70747cfedea7aa9306e0aed7344736d95602c7c85578a2d4b5f23e9a3f1bcd36  $installer" | sha256sum -c -
  legacy=$HOME/.nix-profile
  had_legacy=false
  if [[ -e $legacy || -L $legacy ]]; then had_legacy=true; fi
  sh "$installer" --no-daemon --no-modify-profile --no-channel-add

  # The single-user installer can add a legacy alias even in XDG mode.
  if [[ $had_legacy == false && -L $legacy && -x $profile/bin/nix &&
        $(readlink "$profile") == profiles/profile &&
        $(readlink "$legacy") == "$HOME/.local/state/nix/profiles/profile" &&
        $legacy -ef $profile ]]; then
    unlink "$legacy"
  fi
  verify_profile
fi
bash "$repo/adopt.sh" "${1:-check}"
