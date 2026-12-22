#!/bin/bash
# Exercise the checkout in a disposable home without the live system bus.
set -euo pipefail
repo=$(dirname "$(dirname "$(realpath "$0")")")
exec bwrap --unshare-all --die-with-parent --clearenv --setenv HOME /home/luke \
  --setenv PATH /usr/bin:/bin --ro-bind /usr /usr --ro-bind /etc /etc \
  --hostname h100 --overlay-src /usr/bin --tmp-overlay /usr/bin \
  --tmpfs /etc/apt --tmpfs /usr/share/keyrings \
  --ro-bind-data 3 /etc/profile 3</dev/null \
  --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
  --dev /dev --proc /proc --tmpfs /nix --tmpfs /tmp --dir /home/luke \
  --ro-bind "$repo" /source \
  --chdir /home/luke /bin/bash -euo pipefail <<'TEST'
mkdir -p .local/bin
ln -s /usr/bin/true .local/bin/mise
if bash /source/activation/check-tools.sh 2>/tmp/log; then exit 1; fi
grep -F 'official mise binary' /tmp/log
cp --remove-destination /usr/bin/true .local/bin/mise
ln -sfT /usr/bin/true /usr/bin/gh
ln -sfT /usr/bin/true /usr/bin/sqlite3
ln -sfT /usr/bin/true /usr/bin/shellcheck
ln -sfT /usr/bin/true /usr/bin/ctags-universal
ln -sfT /usr/bin/false /usr/bin/ctags
if bash /source/activation/check-tools.sh; then exit 1; fi
ln -sfT /usr/bin/ctags-universal /usr/bin/ctags
hm=$HOME/.config/home-manager
setup=$hm/machine-setup
mkdir -p "$hm/agents" "$hm/activation" "$setup"
cp /source/machine-setup/*.sh "$setup"
cp /source/{adopt.sh,nix.conf,flake.nix,flake.lock,switch.sh} "$hm"
cp /source/activation/*.sh "$hm/activation"
cp /source/agents/install.sh "$hm/agents"
git init -q "$hm"
git -C "$hm" add .
git -C "$hm" -c user.name=Test -c user.email=test@example.org commit -qm fixture
hostname() { echo "${HOST_TEST:-h100}"; }
systemctl() {
  echo "$*" >> /tmp/services
  case "$1" in
    is-enabled) echo disabled; return 1 ;;
    is-active) echo inactive; return 3 ;;
  esac
  [[ $2 != is-active ]]
}
printf '%s\n' '#!/bin/sh' 'echo "$*" >> /tmp/activation' > /tmp/systemd-run
chmod +x /tmp/systemd-run
export PATH=/tmp:$PATH
dpkg-query() { echo 'installed 1.106.6'; }
sudo() { touch /tmp/privileged; return 1; }
curl() { touch /tmp/download; return 1; }
export -f hostname systemctl dpkg-query sudo curl
# A working Amp can update itself. Never replace it or the Nix-managed links.
mkdir -p .local/bin .amp/bin
cp /usr/bin/true .amp/bin/amp
ln -s /usr/bin/true .local/bin/pi
ln -s /usr/bin/true .local/bin/rex
bash "$hm/agents/install.sh"
[[ .local/bin/amp -ef .amp/bin/amp && ! -e /tmp/download ]]
[[ -L .local/bin/pi && -L .local/bin/rex ]]
reject() {
  if bash "$setup/bootstrap.sh" apply >/tmp/log 2>&1; then exit 1; fi
  grep -F "$1" /tmp/log
}
HOST_TEST=unknown reject 'No Home Manager configuration'
touch /nix/.hidden
reject 'not empty'
unlink /nix/.hidden
bash "$setup/bootstrap.sh" check
[[ ! -e /tmp/download && ! -e /tmp/activation ]]
profile=$HOME/.local/state/nix/profile
mkdir -p "$profile/bin" /nix/store
reject 'Incomplete'
mkdir -p "$profile/etc/profile.d"
echo 'export PATH="$HOME/.local/state/nix/profile/bin:$PATH"' > "$profile/etc/profile.d/nix.sh"
printf '%s\n' '#!/bin/sh' 'echo /tmp/generation' > "$profile/bin/nix"
chmod +x "$profile/bin/nix"
touch .bashrc .bashrc.before-home-manager
reject 'reconcile'
unlink .bashrc.before-home-manager
bash "$setup/bootstrap.sh" apply
grep -F 'HOME_MANAGER_BACKUP_EXT=before-home-manager' /tmp/activation
mkdir -p .local/state/nix/profiles
ln -s missing .local/state/nix/profiles/home-manager
reject 'use switch.sh'
[[ $(wc -l < /tmp/activation) == 1 ]]
mv "$setup" /tmp/setup
bash "$hm/switch.sh"
grep -F "HOME_MANAGER_BACKUP_EXT= /bin/bash $hm/activation/activate.sh /tmp/generation" /tmp/activation
mkdir /tmp/generation
printf '%s\n' '#!/bin/bash' '[[ -z ${HOME_MANAGER_BACKUP_OVERWRITE:-} && -z ${HOME_MANAGER_BACKUP_COMMAND:-} ]]' > /tmp/generation/activate
chmod +x /tmp/generation/activate
xdg-mime() { echo "$*" >> /tmp/browser; }
export -f xdg-mime
bash "$hm/activation/activate.sh" /tmp/generation
[[ ! -e /tmp/browser ]]
HOST_TEST=pop-os bash "$hm/activation/activate.sh" /tmp/generation
grep -Fx 'default helium.desktop text/html x-scheme-handler/http x-scheme-handler/https' /tmp/browser
printf '%s\n' 'touch /tmp/installer-ran' 'exit 7' > "$hm/agents/install.sh"
if HOME_MANAGER_BACKUP_EXT=before-home-manager HOME_MANAGER_BACKUP_OVERWRITE=1 HOME_MANAGER_BACKUP_COMMAND=false \
    bash "$hm/activation/activate.sh" /tmp/generation >/tmp/log; then exit 1; fi
grep -F 'Checking user applications' /tmp/log
[[ -e /tmp/installer-ran ]]
mv /tmp/setup "$setup"
mkdir /etc/apt/sources.list.d
apt-cache() { echo "apt-cache $*" >> /tmp/services; }
export -f apt-cache
bash "$setup/install-tailscale.sh"
grep -F 'is-active tailscaled.service' /tmp/services
[[ ! -e /tmp/privileged && ! -e /tmp/download ]]
touch /usr/share/keyrings/tailscale-archive-keyring.gpg
sudo() {
  case "$1" in
    install) "$@" ;;
    apt-get) [[ ${!#} == update ]] && echo update >> /tmp/services ;;
    *) return 1 ;;
  esac
}
export -f sudo
bash "$setup/install-tailscale.sh" apply
list=/etc/apt/sources.list.d/tailscale.list
grep -F 'signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu ' "$list"
bash "$setup/install-tailscale.sh" apply
[[ $(grep -cx update /tmp/services) == 2 ]]
echo 'administrator-managed' > "$list"
if bash "$setup/install-tailscale.sh" apply; then exit 1; fi
grep -Fx 'administrator-managed' "$list"
if grep -E 'enable |start |restart |stop ' /tmp/services; then exit 1; fi
dpkg-query() { [[ ${!#} == git || ${READY:-} == yes ]] && echo installed; }
sudo() { echo "sudo $*" >> /tmp/tools; }
apt-get() { echo "$*" >> /tmp/tools; }
export -f apt-get sudo dpkg-query
bash "$setup/install-tools.sh"
bash "$setup/install-tools.sh" apply
READY=yes bash "$setup/install-tools.sh" apply
grep -Fx -- '-s install --no-upgrade --no-remove --no-install-recommends shellcheck universal-ctags sqlite3' /tmp/tools
grep -Fx 'sudo apt-get install --no-upgrade --no-remove --no-install-recommends shellcheck universal-ctags sqlite3' /tmp/tools
[[ $(wc -l < /tmp/tools) == 2 ]]
hostname() { echo pop-os; }
export -f hostname
bash "$setup/install-tools.sh" check
grep -Fx -- '-s install --no-upgrade --no-remove --no-install-recommends shellcheck universal-ctags sqlite3 direnv fcitx5 fcitx5-frontend-all fcitx5-config-qt fcitx5-rime librime-plugin-lua' /tmp/tools
TEST
