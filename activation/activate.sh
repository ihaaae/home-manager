#!/bin/bash
set -eo pipefail
export PATH="$HOME/.local/state/nix/profile/bin:$PATH"
if [[ -z ${HOME_MANAGER_BACKUP_EXT:-} ]]; then
  unset HOME_MANAGER_BACKUP_EXT
fi

# Remote access is opt-in. Only recover services that were running before activation.
running=()
for unit in amp-runner.service rex.service; do
  if systemctl --user is-active --quiet "$unit"; then
    running+=("$unit")
  fi
done

status=0
"$1/activate" || status=$?
for unit in "${running[@]}"; do
  if ! systemctl --user is-active --quiet "$unit"; then
    echo "Restoring $unit"
    systemctl --user start "$unit" || status=1
  fi
  state=$(systemctl --user is-active "$unit") || status=1
  echo "$unit: $state"
done
proxy=$HOME/.config/sing-box
if [[ $status == 0 && -f $proxy/subscription && ! -e $proxy/config.json ]]; then
  systemctl --user start sing-box-update.timer sing-box-update.service || status=1
fi
if [[ $status == 0 ]]; then
  here=$(dirname "$0")
  source "$here/host.sh"
  # A fresh login picks up the proxy even on the first installation.
  /bin/bash -l "$here/../agents/install.sh" || status=1
  if [[ $status == 0 && $host == pop-os ]]; then
    # xdg-settings set moves MimeType into the last desktop action on COSMIC.
    xdg-mime default helium.desktop text/html x-scheme-handler/http x-scheme-handler/https || status=1
  fi
fi
echo "Activation and service checks finished with status $status"
exit "$status"
