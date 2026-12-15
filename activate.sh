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
echo "Activation and service checks finished with status $status"
exit "$status"
