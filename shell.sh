# Remote SSH commands also need the profile and the local proxy.
if [ -z "${NIX_PROFILES:-}" ]; then
  # Amp Runner sets PATH but does not source nix.sh, which prepends this path.
  PATH=${PATH#"$HOME/.local/state/nix/profile/bin:"}
fi
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
case ":$PATH:" in
  *":$HOME/.local/state/nix/profile/bin:"*) ;;
  *) . "$HOME/.local/state/nix/profile/etc/profile.d/nix.sh" ;;
esac
. "$HOME/.local/state/nix/profile/etc/profile.d/hm-session-vars.sh"

if systemctl --user is-active --quiet sing-box.service 2>/dev/null &&
   ss -Hlntp 'sport = :2081' 2>/dev/null | grep -q '127\.0\.0\.1:2081 .*"sing-box"'; then
  export http_proxy="http://127.0.0.1:2081"
  export https_proxy="$http_proxy"
  export all_proxy="socks5://127.0.0.1:2081"
  export no_proxy="localhost,127.0.0.1,::1,.ts.net,.tailscale.com"
  export HTTP_PROXY="$http_proxy" HTTPS_PROXY="$https_proxy"
  export ALL_PROXY="$all_proxy" NO_PROXY="$no_proxy"
fi

case $- in *i*) ;; *) return 0 ;; esac
[ -n "${BASH_VERSION:-}" ] || return 0
. /etc/skel/.bashrc
export EDITOR=vim
HISTFILE="$HOME/.local/state/bash/history"
eval "$(direnv hook bash)"
eval "$(atuin init bash)"
