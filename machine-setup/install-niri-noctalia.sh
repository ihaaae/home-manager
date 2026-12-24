#!/bin/bash
set -euo pipefail
if [[ $# -gt 1 || ( ${1:-check} != check && ${1:-} != apply ) ||
      $(id -un) != luke || $(hostname -s) != pop-os ]]; then
  echo 'Run as luke on pop-os: bash install-niri-noctalia.sh [check|apply]' >&2
  exit 1
fi
mode=${1:-check}

noctalia_key=/usr/share/keyrings/nickh-archive-keyring.gpg
noctalia_list=/etc/apt/sources.list.d/noctalia-resolute.list
noctalia_url=https://pkg.noctalia.dev/deb
noctalia_digest=d5ec77cefd34934c484226ec29cc05254422c5ef59ca813b18dcdc15369a5a53
noctalia_keyring_deb=https://pkg.noctalia.dev/deb/nickh-archive-keyring.deb
noctalia_keyring_digest=2f58e934a5983b41dbd0d9e30fbf246f7eaef1d0c02132cf1d6f69cb87c1074f
noctalia_fingerprint=C2A7E07FB3D746BDF2A245CD683B67D7BC99A9B7
dux_key=/usr/share/keyrings/duxlabs-dux-repo.gpg
dux_list=/etc/apt/sources.list.d/duxlabs-dux-repo.list
dux_url=https://ppa.launchpadcontent.net/duxlabs/dux-repo/ubuntu
dux_digest=8e5e11daa8b2e2e704110332881b938b81055066b8460fcf8b7a91483cdf8e96
dux_fingerprint=6354D7C7146C2DD8F98892895ABFA2A5F21E824E

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for file in "$noctalia_key" "$noctalia_list" "$dux_key" "$dux_list"; do
  if [[ -L $file || ( -e $file && ! -f $file ) ]]; then
    echo "Review the existing $file before continuing." >&2
    exit 1
  fi
done

printf 'deb [signed-by=%s] %s/ resolute/\n' "$noctalia_key" "$noctalia_url" > "$tmp/noctalia-legacy.list"
printf 'deb [signed-by=%s] %s/ resolute/\ndeb [signed-by=%s] %s/ resolute-backports/\n' \
  "$noctalia_key" "$noctalia_url" "$noctalia_key" "$noctalia_url" > "$tmp/noctalia-resolute.list"
printf 'deb [signed-by=%s] %s resolute main\n' "$dux_key" "$dux_url" > "$tmp/duxlabs-dux-repo.list"

noctalia_list_update=false
check_source() {
  local list=$1 url=$2 expected=$3 legacy=${4:-} file
  if [[ -e $list ]] && ! cmp -s "$expected" "$list"; then
    if [[ -n $legacy ]] && cmp -s "$legacy" "$list"; then
      noctalia_list_update=true
    else
      echo "Review the existing $list before continuing." >&2
      exit 1
    fi
  fi
  for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources}; do
    [[ -f $file && $file != "$list" ]] || continue
    if grep -Fq "${url#https://}" "$file"; then
      echo "Review the existing $url source in $file first." >&2
      exit 1
    fi
  done
}
check_source "$noctalia_list" "$noctalia_url" "$tmp/noctalia-resolute.list" "$tmp/noctalia-legacy.list"
check_source "$dux_list" "$dux_url" "$tmp/duxlabs-dux-repo.list"

if [[ -e $noctalia_key ]]; then
  cp "$noctalia_key" "$tmp/noctalia.gpg"
else
  curl -qfsSL --proto '=https' --retry 2 "$noctalia_keyring_deb" -o "$tmp/keyring.deb"
  echo "$noctalia_keyring_digest  $tmp/keyring.deb" | sha256sum -c - >/dev/null
  dpkg-deb -x "$tmp/keyring.deb" "$tmp/keyring"
  cp "$tmp/keyring/usr/share/keyrings/nickh-archive-keyring.gpg" "$tmp/noctalia.gpg"
fi
echo "$noctalia_digest  $tmp/noctalia.gpg" | sha256sum -c -
fingerprint=$(gpg --show-keys --with-colons "$tmp/noctalia.gpg" | awk -F: '$1 == "fpr" { print $10; exit }')
if [[ $fingerprint != "$noctalia_fingerprint" ]]; then
  echo 'Unexpected Noctalia signing key fingerprint.' >&2
  exit 1
fi

if [[ -e $dux_key ]]; then
  cp "$dux_key" "$tmp/dux.gpg"
else
  curl -qfsSL --proto '=https' --retry 2 \
    "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x${dux_fingerprint}&options=mr" -o "$tmp/dux.asc"
  gpg --dearmor < "$tmp/dux.asc" > "$tmp/dux.gpg"
fi
echo "$dux_digest  $tmp/dux.gpg" | sha256sum -c -
fingerprint=$(gpg --show-keys --with-colons "$tmp/dux.gpg" | awk -F: '$1 == "fpr" { print $10; exit }')
if [[ $fingerprint != "$dux_fingerprint" ]]; then
  echo 'Unexpected Dux Labs signing key fingerprint.' >&2
  exit 1
fi

curl -qfsSL --proto '=https' --retry 2 "$noctalia_url/resolute/InRelease" -o "$tmp/noctalia-InRelease"
gpgv --keyring "$tmp/noctalia.gpg" "$tmp/noctalia-InRelease"
curl -qfsSL --proto '=https' --retry 2 "$noctalia_url/resolute-backports/InRelease" -o "$tmp/noctalia-backports-InRelease"
gpgv --keyring "$tmp/noctalia.gpg" "$tmp/noctalia-backports-InRelease"
curl -qfsSL --proto '=https' --retry 2 "$dux_url/dists/resolute/InRelease" -o "$tmp/dux-InRelease"
gpgv --keyring "$tmp/dux.gpg" "$tmp/dux-InRelease"

curl -qfsSL --proto '=https' --retry 2 "$noctalia_url/resolute/Packages" -o "$tmp/noctalia-Packages"
curl -qfsSL --proto '=https' --retry 2 "$noctalia_url/resolute-backports/Packages" -o "$tmp/noctalia-backports-Packages"
curl -qfsSL --proto '=https' --retry 2 "$dux_url/dists/resolute/main/binary-amd64/Packages.gz" -o "$tmp/dux-Packages.gz"
gzip -dc "$tmp/dux-Packages.gz" > "$tmp/dux-Packages"
package_version() {
  awk -v package="$2" 'BEGIN { RS=""; FS="\n" }
    $1 == "Package: " package {
      for (i = 1; i <= NF; i++) {
        if ($i ~ /^Version: /) { sub(/^Version: /, "", $i); print $i; exit }
      }
    }' "$1"
}
niri_version=$(package_version "$tmp/dux-Packages" niri)
noctalia_version=$(package_version "$tmp/noctalia-Packages" noctalia)
luciole_version=$(package_version "$tmp/noctalia-Packages" luciole)
noctalia_greeter_version=$(package_version "$tmp/noctalia-backports-Packages" noctalia-greeter)
if [[ -z $niri_version || -z $noctalia_version || -z $luciole_version || -z $noctalia_greeter_version ]]; then
  echo 'The repositories do not provide the expected niri, noctalia, luciole and noctalia-greeter packages.' >&2
  exit 1
fi

echo "niri $niri_version from $dux_url"
echo "noctalia $noctalia_version from $noctalia_url"
echo "luciole $luciole_version from $noctalia_url"
echo "noctalia-greeter $noctalia_greeter_version from $noctalia_url resolute-backports"
cat "$tmp/duxlabs-dux-repo.list" "$tmp/noctalia-resolute.list"
if [[ $mode == check ]]; then
  echo 'Checked only. Apply adds both APT sources and installs niri, noctalia, luciole, xdg-desktop-portal-gnome and ddcutil.'
  exit 0
fi

if [[ ! -e $noctalia_key ]]; then sudo install -m 0644 "$tmp/noctalia.gpg" "$noctalia_key"; fi
if [[ ! -e $dux_key ]]; then sudo install -m 0644 "$tmp/dux.gpg" "$dux_key"; fi
if [[ ! -e $noctalia_list || $noctalia_list_update == true ]]; then
  sudo install -m 0644 "$tmp/noctalia-resolute.list" "$noctalia_list"
fi
if [[ ! -e $dux_list ]]; then sudo install -m 0644 "$tmp/duxlabs-dux-repo.list" "$dux_list"; fi
sudo apt-get -o Dir::Etc::sourcelist="$noctalia_list" -o Dir::Etc::sourceparts=- \
  -o APT::Get::List-Cleanup=false --error-on=any update
sudo apt-get -o Dir::Etc::sourcelist="$dux_list" -o Dir::Etc::sourceparts=- \
  -o APT::Get::List-Cleanup=false --error-on=any update
apt-cache policy niri noctalia luciole xdg-desktop-portal-gnome ddcutil | sed -n '1,40p'
sudo apt-get install --no-upgrade --no-remove --no-install-recommends \
  niri noctalia luciole xdg-desktop-portal-gnome ddcutil

/usr/bin/niri --version
/usr/bin/noctalia --version
/usr/bin/luciole --version
dpkg-query -W -f='Installed: ${Package} ${Version}\n' xdg-desktop-portal-gnome ddcutil luciole
xdg-mime default dev.noctalia.luciole.desktop inode/directory
if [[ ! -f /usr/share/wayland-sessions/niri.desktop || ! -f /usr/share/wayland-sessions/cosmic.desktop ]]; then
  echo 'Expected both Niri and COSMIC session files after installation.' >&2
  exit 1
fi
dpkg-query -W -f='COSMIC session remains: ${Package} ${Status} ${Version}\n' cosmic-session
echo 'Installed. Run bash ~/.config/home-manager/switch.sh, then sign out and choose Niri in COSMIC Greeter.'
