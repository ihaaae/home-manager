# shellcheck shell=bash
# Sourced by the package-specific installers after checking the host and arguments.
: "${key:?}" "${list:?}" "${url:?}" "${package:?}" "${digest:?}"
entry="deb [signed-by=$key] $url stable main"
for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources}; do
  [[ -f $file && $file != "$list" ]] || continue
  if grep -Fq "${url#https://}" "$file"; then
    echo "Review the existing $package source in $file first." >&2
    exit 1
  fi
done
if [[ -L $list || ( -e $list && ( ! -f $list || $(cat "$list") != "$entry" ) ) || -L $key ]]; then
  echo "Review the existing $package source and keyring before continuing." >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [[ -e $key ]]; then
  cp "$key" "$tmp/key.gpg"
else
  download_key > "$tmp/key.gpg"
fi
echo "$digest  $tmp/key.gpg" | sha256sum -c -
curl -qfsSL --proto '=https' "$url/dists/stable/InRelease" -o "$tmp/InRelease"
gpgv --keyring "$tmp/key.gpg" "$tmp/InRelease"
echo "$entry"
[[ ${1:-check} == apply ]] || exit 0
if [[ ! -e $key ]]; then sudo install -m 0644 "$tmp/key.gpg" "$key"; fi
if [[ ! -e $list ]]; then
  echo "$entry" > "$tmp/vendor.list"
  sudo install -m 0644 "$tmp/vendor.list" "$list"
fi
sudo apt-get -o Dir::Etc::sourcelist="$list" -o Dir::Etc::sourceparts=- \
  -o APT::Get::List-Cleanup=false --error-on=any update
apt-cache policy "$package" | sed -n '1,10p'
sudo apt-get install --no-remove --no-upgrade --no-install-recommends "$package"
