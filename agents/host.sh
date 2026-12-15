# shellcheck shell=bash
host=$(hostname -s)
host=${host,,}
case "$host" in
  a800) access=(--remote-control-terminal) ;;
  h100) access=(--remote-control-portals) ;;
  3090) access=() ;;
  *) echo "No Home Manager configuration for host: $host" >&2; exit 1 ;;
esac

run_amp_runner() {
  exec "$HOME/.local/bin/amp" --no-tui --runner-id "$host" "${access[@]}"
}
