# shellcheck shell=bash
host=$(hostname -s)
host=${host,,}
case "$host" in
  a800|h100|3090|pop-os) ;;
  *) echo "No Home Manager configuration for host: $host" >&2; exit 1 ;;
esac
