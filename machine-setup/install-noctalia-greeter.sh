#!/bin/bash
set -euo pipefail
if [[ $# -gt 1 || ( ${1:-check} != check && ${1:-} != apply ) ||
      $(id -un) != luke || $(hostname -s) != pop-os ]]; then
  echo 'Run as luke on pop-os: bash install-noctalia-greeter.sh [check|apply]' >&2
  exit 1
fi
mode=${1:-check}

noctalia_key=/usr/share/keyrings/nickh-archive-keyring.gpg
noctalia_list=/etc/apt/sources.list.d/noctalia-resolute.list
noctalia_url=https://pkg.noctalia.dev/deb
noctalia_digest=d5ec77cefd34934c484226ec29cc05254422c5ef59ca813b18dcdc15369a5a53
noctalia_fingerprint=C2A7E07FB3D746BDF2A245CD683B67D7BC99A9B7

greeter_user=_greetd
greeter_home=/var/lib/greetd
greeter_state=/var/lib/noctalia-greeter
greeter_config=$greeter_state/greeter.toml
pam_service=/etc/pam.d/greetd
pam_greeter_service=/etc/pam.d/greetd-greeter
greetd_package_config=/etc/greetd/noctalia-greeter.toml
greetd_local_config=/etc/greetd/noctalia-greeter-local.toml
# Shadow the package's /usr/lib drop-in so it cannot override the local config.
greetd_dropin=/etc/systemd/system/greetd.service.d/noctalia-greeter.conf
greetd_old_dropin=/etc/systemd/system/greetd.service.d/20-noctalia-local.conf
dm_link=/etc/systemd/system/display-manager.service
cosmic_dm=/usr/lib/systemd/system/cosmic-greeter.service
cosmic_dconf_profile=/usr/share/dconf/profile/cosmic

drm_card=
for card in /dev/dri/card[0-9]*; do
  [[ -e $card ]] || continue
  card_name=${card##*/}
  for status in /sys/class/drm/"$card_name"-*/status; do
    if [[ -r $status && $(<"$status") == connected ]]; then
      drm_card=$card
      break 2
    fi
  done
done
greetd_config_active=$greetd_package_config
if [[ -n $drm_card || -e $greetd_dropin ]]; then
  greetd_config_active=$greetd_local_config
fi

if [[ ! -f $noctalia_key ]]; then
  echo 'Run install-niri-noctalia.sh apply first to add the Noctalia APT repository.'
  exit 1
fi
echo "$noctalia_digest  $noctalia_key" | sha256sum -c - >/dev/null
fingerprint=$(gpg --show-keys --with-colons "$noctalia_key" | awk -F: '$1 == "fpr" { print $10; exit }')
if [[ $fingerprint != "$noctalia_fingerprint" ]]; then
  echo 'Unexpected Noctalia signing key fingerprint.' >&2
  exit 1
fi
if [[ ! -f $noctalia_list ]] ||
   ! grep -Fq "$noctalia_url" "$noctalia_list" ||
   ! grep -Fq 'resolute-backports/' "$noctalia_list"; then
  echo 'Run install-niri-noctalia.sh apply first to add the Noctalia backports suite.' >&2
  exit 1
fi

candidate=$(apt-cache policy noctalia-greeter | awk '/Candidate:/ { print $2 }')
if [[ -z $candidate || $candidate == '(none)' ]]; then
  echo 'Noctalia Greeter is not in the current APT cache; run install-niri-noctalia.sh apply first.' >&2
  exit 1
fi

current_dm=$(readlink -f "$dm_link" 2>/dev/null || true)
if [[ $current_dm != /usr/lib/systemd/system/greetd.service && $current_dm != "$cosmic_dm" ]]; then
  echo "Unexpected display manager: ${current_dm:-none}" >&2
  exit 1
fi

echo "Noctalia Greeter $candidate from $noctalia_url resolute-backports"
if getent passwd "$greeter_user" >/dev/null; then
  echo "System account $greeter_user already exists."
else
  echo "Will create system account $greeter_user in the video, input and render groups."
fi
if [[ -d $greeter_home ]]; then
  echo "Greeter home $greeter_home already exists."
else
  echo "Will create greeter home $greeter_home."
fi
if [[ -n $drm_card ]]; then
  echo "Connected DRM card $drm_card found; will pin the greeter compositor to it with WLR_DRM_DEVICES."
elif [[ -e $greetd_local_config || -e $greetd_dropin ]]; then
  echo 'No connected DRM card found; keeping the existing local greeter files.' >&2
else
  echo 'No connected DRM card found; will keep the package greeter display configuration.' >&2
fi
if [[ -e $greetd_old_dropin ]]; then
  echo "Will remove obsolete $greetd_old_dropin."
fi
for file in "$pam_service" "$pam_greeter_service"; do
  if [[ -e $file ]]; then
    echo "Keeping existing $file."
  else
    echo "Will create $file."
  fi
done
if [[ $current_dm == /usr/lib/systemd/system/greetd.service ]]; then
  echo 'greetd.service is already the display manager.'
else
  echo "Will replace display manager $current_dm with greetd.service, disable cosmic-greeter and cosmic-greeter-daemon, and leave the current session running."
fi
echo 'Will install noctalia-greeter, initialize its state, set the default session to niri and migrate the COSMIC dconf profile to the default user database.'
if [[ $mode == check ]]; then
  echo 'Checked only. Apply makes these changes; reboot switches the login screen to Noctalia Greeter.'
  exit 0
fi

if ! getent group "$greeter_user" >/dev/null; then
  sudo groupadd --system "$greeter_user"
fi
if ! getent passwd "$greeter_user" >/dev/null; then
  sudo useradd --system --gid "$greeter_user" --home-dir "$greeter_home" \
    --no-create-home --shell /usr/sbin/nologin --comment 'System Greeter' "$greeter_user"
elif [[ $(getent passwd "$greeter_user" | cut -d: -f6) != "$greeter_home" ]]; then
  sudo usermod --home "$greeter_home" "$greeter_user"
fi
for group in video input render; do
  if getent group "$group" >/dev/null; then
    sudo usermod -aG "$group" "$greeter_user"
  fi
done
sudo install -d -m 0750 -o "$greeter_user" -g "$greeter_user" "$greeter_home"
sudo chown "$greeter_user:$greeter_user" "$greeter_home"
sudo chmod 0750 "$greeter_home"

read -r -d '' pam_user <<'EOF' || true
#%PAM-1.0
auth    requisite       pam_nologin.so
auth    required        pam_succeed_if.so user != root quiet_success
@include common-auth
auth    optional        pam_gnome_keyring.so
@include common-account
session required        pam_loginuid.so
session optional        pam_keyinit.so force revoke
session required        pam_limits.so
session required        pam_env.so readenv=1
session required        pam_env.so readenv=1 user_readenv=1 envfile=/etc/default/locale
@include common-session
session optional        pam_gnome_keyring.so auto_start
@include common-password
EOF
read -r -d '' pam_greeter <<'EOF' || true
#%PAM-1.0
@include common-auth
@include common-account
@include common-session
EOF
if [[ ! -e $pam_service ]]; then
  printf '%s\n' "$pam_user" | sudo tee "$pam_service" >/dev/null
  sudo chmod 0644 "$pam_service"
fi
if [[ ! -e $pam_greeter_service ]]; then
  printf '%s\n' "$pam_greeter" | sudo tee "$pam_greeter_service" >/dev/null
  sudo chmod 0644 "$pam_greeter_service"
fi

sudo apt-get install --no-upgrade --no-remove --no-install-recommends noctalia-greeter
/usr/bin/noctalia-greeter --version
sudo env GREETER_USER="$greeter_user" /usr/bin/noctalia-greeter-apply-appearance --setup-system
tmp_greeter=$(mktemp)
sudo cat "$greeter_config" | awk '
  function emit_default() {
    if (!default_written) {
      print "default = \"niri\""
      default_written = 1
    }
  }
  BEGIN { in_session = 0; session_seen = 0; default_written = 0 }
  /^[[:space:]]*\[/ {
    if (in_session) emit_default()
    in_session = ($0 ~ /^[[:space:]]*\[[[:space:]]*session[[:space:]]*\][[:space:]]*(#.*)?$/)
    if (in_session) {
      session_seen = 1
      default_written = 0
    }
    print
    next
  }
  in_session && /^[[:space:]]*default[[:space:]]*=/ {
    emit_default()
    next
  }
  { print }
  END {
    if (in_session) emit_default()
    if (!session_seen) {
      print ""
      print "[session]"
      print "default = \"niri\""
    }
  }
' > "$tmp_greeter"
sudo install -m 0644 -o "$greeter_user" -g "$greeter_user" "$tmp_greeter" "$greeter_config"
rm -f "$tmp_greeter"
sudo chown "$greeter_user:$greeter_user" "$greeter_state" "$greeter_config" "$greeter_state/sync.toml"

if [[ -n $drm_card ]]; then
  sudo install -d -m 0755 "$(dirname "$greetd_local_config")" "$(dirname "$greetd_dropin")"
  printf '[terminal]\nvt = 7\n\n[default_session]\ncommand = "/usr/bin/env WLR_DRM_DEVICES=%s /usr/bin/noctalia-greeter-session"\nuser = "%s"\n' \
    "$drm_card" "$greeter_user" | sudo tee "$greetd_local_config" >/dev/null
  sudo chmod 0644 "$greetd_local_config"
  printf '# Managed by machine-setup/install-noctalia-greeter.sh.\n[Service]\nExecStart=\nExecStart=greetd --config %s\n' \
    "$greetd_local_config" | sudo tee "$greetd_dropin" >/dev/null
  sudo chmod 0644 "$greetd_dropin"
fi
sudo rm -f "$greetd_old_dropin"

if [[ $(readlink -f "$dm_link" 2>/dev/null || true) != /usr/lib/systemd/system/greetd.service ]]; then
  sudo systemctl disable cosmic-greeter.service cosmic-greeter-daemon.service >/dev/null 2>&1 || true
  if [[ $(readlink -f "$dm_link" 2>/dev/null || true) == "$cosmic_dm" ]]; then
    sudo rm -f "$dm_link"
  fi
  sudo systemctl enable greetd.service
fi
sudo systemctl daemon-reload
if [[ -f /etc/X11/default-display-manager ]]; then
  printf '/usr/bin/greetd\n' | sudo tee /etc/X11/default-display-manager >/dev/null
fi

if [[ $(readlink -f "$dm_link" 2>/dev/null || true) != /usr/lib/systemd/system/greetd.service ]]; then
  echo 'display-manager.service does not point to greetd.service.' >&2
  exit 1
fi
greetd_exec=$(systemctl show -p ExecStart --value greetd.service)
if [[ $greetd_exec != *"--config $greetd_config_active "* ]]; then
  echo "greetd.service does not load $greetd_config_active: $greetd_exec" >&2
  exit 1
fi
if ! getent passwd "$greeter_user" >/dev/null; then
  echo "System account $greeter_user was not created." >&2
  exit 1
fi
if [[ ! -d $greeter_home ]]; then
  echo "Greeter home $greeter_home was not created." >&2
  exit 1
fi
if [[ $(stat -c '%U:%G' "$greeter_home") != "$greeter_user:$greeter_user" ]]; then
  echo "Greeter home $greeter_home has unexpected ownership." >&2
  exit 1
fi

dconf_bin=$(command -v dconf 2>/dev/null || true)
if [[ -z $dconf_bin ]]; then
  dconf_bin=$(compgen -G '/nix/store/*-dconf-*/bin/dconf' | sort -V | tail -n 1 || true)
fi
if [[ -f $HOME/.config/dconf/cosmic ]]; then
  if [[ -z $dconf_bin ]]; then
    echo 'dconf CLI not found; leaving ~/.config/dconf/cosmic in place.' >&2
  elif [[ ! -f $cosmic_dconf_profile ]]; then
    echo "dconf profile $cosmic_dconf_profile not found; leaving ~/.config/dconf/cosmic in place." >&2
  else
    tmp_dconf=$(mktemp)
    if DCONF_PROFILE="$cosmic_dconf_profile" "$dconf_bin" dump / > "$tmp_dconf" &&
       [[ -s $tmp_dconf ]] &&
       env -u DCONF_PROFILE "$dconf_bin" load / < "$tmp_dconf"; then
      rm -f "$tmp_dconf" "$HOME/.config/dconf/cosmic"
      echo 'Migrated the COSMIC dconf profile to the default user database.'
    else
      rm -f "$tmp_dconf"
      echo 'Could not migrate the COSMIC dconf profile; leaving it in place.' >&2
    fi
  fi
fi

echo 'Configured. Reboot to switch the login screen to Noctalia Greeter.'
