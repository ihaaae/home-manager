#!/bin/bash
# Run separately from Home Manager with the Bluetooth keyboard connected.
set -euo pipefail
[[ $(hostname -s) == pop-os ]] || { echo 'Only supported on pop-os.' >&2; exit 1; }

keyboards=()
for event in /sys/class/input/event*; do
  dev=$event/device
  if [[ $(<"$dev/name") == 'Keychron K3 Max Keyboard' &&
        $(<"$dev/id/bustype") == 0005 && $(<"$dev/id/vendor") == 3434 &&
        $(<"$dev/id/product") == 0a38 ]]; then
    keyboards+=("$event")
  fi
done
if (( ${#keyboards[@]} != 1 )); then
  echo 'Connect exactly one Keychron K3 Max over Bluetooth.' >&2
  exit 1
fi
event=${keyboards[0]}
address=$(<"$event/device/uniq")
[[ $address =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]] || exit 1

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
rule=99-luke-keychron.rules
cat > "$dir/$rule" <<EOF
ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_KEYBOARD}=="1", ATTRS{name}=="Keychron K3 Max Keyboard", ATTRS{uniq}=="$address", RUN+="/usr/bin/setfacl -m u:luke:r-- %N"
EOF
udevadm verify "$dir/$rule"
node=/dev/input/${event##*/}
udevadm test --extra-rules-dir="$dir" --action=change "$event" 2>&1 |
  grep -F "Set command: /usr/bin/setfacl -m u:luke:r-- $node" >/dev/null
if (( EUID != 0 )); then
  echo 'Rule checked only. Run as root to install.'
  exit 0
fi
target=/etc/udev/rules.d/$rule
if [[ -e $target ]] && ! cmp -s "$dir/$rule" "$target"; then
  echo "Refusing to replace a different rule at $target." >&2
  exit 1
fi
install -m 0644 "$dir/$rule" "$target"
udevadm control --reload-rules
udevadm trigger --action=change --settle "$event"
getfacl -cp "$node" | grep -Fx 'user:luke:r--'
