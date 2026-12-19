# Remote SSH commands also need the profile and the local proxy.
if [ "${LC_CTYPE:-}" = UTF-8 ]; then unset LC_CTYPE; fi
_hm_rest=$PATH:
if [ -z "${NIX_PROFILES:-}" ]; then
  . "$HOME/.local/state/nix/profile/etc/profile.d/nix.sh"
fi
# Keep an active virtualenv first and append other inherited directories once.
_hm_path='@commandPath@'
if [ -n "${VIRTUAL_ENV:-}" ] && [ "${_hm_rest%%:*}" = "$VIRTUAL_ENV/bin" ]; then
  _hm_path="$VIRTUAL_ENV/bin:$_hm_path"
fi
while [ -n "$_hm_rest" ]; do
  _hm_dir=${_hm_rest%%:*}
  _hm_rest=${_hm_rest#*:}
  case "$_hm_dir" in ''|"$HOME/.amp/bin") continue ;; esac
  case ":$_hm_path:" in
    *":$_hm_dir:"*) ;;
    *) _hm_path="$_hm_path:$_hm_dir" ;;
  esac
done
export PATH="$_hm_path"
unset _hm_dir _hm_rest _hm_path
. "$HOME/.local/state/nix/profile/etc/profile.d/hm-session-vars.sh"

if systemctl --user is-active --quiet sing-box.service 2>/dev/null &&
   ss -Hlntp 'sport = :2081' 2>/dev/null | grep -q '127\.0\.0\.1:2081 .*"sing-box"'; then
  export http_proxy="http://127.0.0.1:2081"
  export https_proxy="$http_proxy"
  # HTTPX parses ALL_PROXY even for local requests and may not have socksio.
  export all_proxy="$http_proxy"
  export no_proxy="localhost,127.0.0.1,::1,.ts.net,.tailscale.com"
  export HTTP_PROXY="$http_proxy" HTTPS_PROXY="$https_proxy"
  export ALL_PROXY="$all_proxy" NO_PROXY="$no_proxy"
else
  # A child shell may inherit our proxy after the service stops.
  for _hm_var in http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY; do
    case "$(printenv "$_hm_var")" in
      http://127.0.0.1:2081) unset "$_hm_var" ;;
    esac
  done
  unset _hm_var
fi

if [ -n "${BASH_VERSION:-}" ] && [ "${-#*i}" != "$-" ]; then
  . /etc/skel/.bashrc
  export EDITOR=vim VISUAL=vim
  HISTFILE="$HOME/.local/state/bash/history"
  eval "$(mise activate bash)"
  eval "$(direnv hook bash)"
  eval "$(atuin init bash --disable-up-arrow --disable-ai)"
fi
