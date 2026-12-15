# Remote SSH commands also need the profile and the local proxy.
if [ "${LC_CTYPE:-}" = UTF-8 ]; then unset LC_CTYPE; fi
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

_hm_proxy_port=
if systemctl --user is-active --quiet sing-box.service 2>/dev/null &&
     ss -Hlntp 'sport = :2081' 2>/dev/null | grep -q '127\.0\.0\.1:2081 .*"sing-box"'; then
  _hm_proxy_port=2081
elif systemctl is-active --quiet sing-box.service 2>/dev/null &&
     ss -Hlnt 'sport = :2080' 2>/dev/null | grep -q '127\.0\.0\.1:2080 '; then
  _hm_proxy_port=2080
fi
if [ -n "$_hm_proxy_port" ]; then
  export http_proxy="http://127.0.0.1:$_hm_proxy_port"
  export https_proxy="$http_proxy"
  # HTTPX parses ALL_PROXY even for local requests and may not have socksio.
  export all_proxy="$http_proxy"
  export no_proxy="localhost,127.0.0.1,::1,.ts.net,.tailscale.com"
  export HTTP_PROXY="$http_proxy" HTTPS_PROXY="$https_proxy"
  export ALL_PROXY="$all_proxy" NO_PROXY="$no_proxy"
fi
unset _hm_proxy_port

if [ -n "${BASH_VERSION:-}" ] && [ "${-#*i}" != "$-" ]; then
  . /etc/skel/.bashrc
  export EDITOR=vim VISUAL=vim
  HISTFILE="$HOME/.local/state/bash/history"
  eval "$(mise activate bash)"
  eval "$(direnv hook bash)"
  eval "$(atuin init bash --disable-up-arrow --disable-ai)"
fi
