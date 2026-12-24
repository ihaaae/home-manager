set -euo pipefail

qemu="@qemu@"
ovmf_code="@ovmf-code@"
ovmf_vars_template="@ovmf-vars@"

# Nixpkgs Mesa looks for drivers under NixOS's /run/opengl-driver by default.
export GBM_BACKENDS_PATH="@mesa@/lib/gbm"
export LIBGL_DRIVERS_PATH="@mesa@/lib/dri"
export __EGL_VENDOR_LIBRARY_FILENAMES="@mesa@/share/glvnd/egl_vendor.d/50_mesa.json"

vm_dir="${XDG_DATA_HOME:-$HOME/.local/share}/qemu/nixos-vm"
disk="$vm_dir/nixos-vm.qcow2"
vars="$vm_dir/OVMF_VARS.fd"
pidfile="$vm_dir/qemu.pid"
monitor="$vm_dir/monitor.sock"
serial_log="$vm_dir/serial.log"

usage() {
  cat <<'EOF'
Usage: nixos-vm-run <command> [args]

Commands:
  start              Start the NixOS VM in the background
  stop               Ask the guest to power off, forcing it after 30 seconds
  status             Show whether the VM is running and how to connect
  monitor <command>  Send a command to the QEMU monitor
  screenshot <file>  Save a screenshot of the VNC console (PNG recommended)
EOF
}

running() {
  [[ -f $pidfile ]] && kill -0 "$(cat "$pidfile")" 2>/dev/null
}

monitor_cmd() {
  if ! running; then
    echo 'nixos-vm is not running.' >&2
    exit 1
  fi
  printf '%s\n' "$*" | socat - "UNIX-CONNECT:$monitor"
}

start() {
  if running; then
    echo "nixos-vm is already running (pid $(cat "$pidfile"))."
    return 0
  fi
  if [[ ! -f $disk ]]; then
    cat >&2 <<EOF
Missing $disk.
Build and install the image first:
  nix build .#nixos-vm-image
  install -Dm644 result/nixos.qcow2 "$disk"
EOF
    exit 1
  fi

  install -d -m 0700 "$vm_dir"
  if [[ ! -f $vars ]]; then
    install -m 0644 "$ovmf_vars_template" "$vars"
  fi
  rm -f "$pidfile" "$monitor"

  render_node="${NIXOS_VM_RENDER_NODE:-/dev/dri/renderD128}"

  "$qemu" \
    -name nixos-vm \
    -machine q35,accel=kvm \
    -cpu host \
    -smp 16 \
    -m 32768 \
    -drive if=pflash,format=raw,readonly=on,file="$ovmf_code" \
    -drive if=pflash,format=raw,file="$vars" \
    -drive "file=$disk,if=virtio,format=qcow2,cache=writeback,discard=unmap" \
    -device virtio-net-pci,netdev=net0 \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22" \
    -device virtio-vga-gl,xres=1920,yres=1080 \
    -display "egl-headless,rendernode=$render_node" \
    -device qemu-xhci -device usb-tablet -device usb-kbd \
    -device virtio-rng-pci \
    -vnc 127.0.0.1:1 \
    -monitor "unix:$monitor,server=on,wait=off" \
    -chardev "file,id=serial0,path=$serial_log,append=on" \
    -serial chardev:serial0 \
    -daemonize \
    -pidfile "$pidfile"

  echo "Started nixos-vm (pid $(cat "$pidfile"))."
  echo 'VNC: 127.0.0.1:5901'
  echo 'SSH: ssh -p 2222 -i ~/.ssh/nixos-vm luke@127.0.0.1'
}

stop() {
  if ! running; then
    echo 'nixos-vm is not running.'
    return 0
  fi
  monitor_cmd 'system_powerdown' >/dev/null || true
  for _ in {1..30}; do
    if ! running; then
      echo 'Stopped.'
      return 0
    fi
    sleep 1
  done
  kill "$(cat "$pidfile")"
  echo 'Forced stop.'
}

status() {
  if running; then
    echo "running (pid $(cat "$pidfile"))"
    echo 'VNC: 127.0.0.1:5901'
    echo 'SSH: ssh -p 2222 -i ~/.ssh/nixos-vm luke@127.0.0.1'
  else
    echo 'not running'
  fi
}

case "${1:-}" in
  start)
    start
    ;;
  stop)
    stop
    ;;
  status)
    status
    ;;
  monitor)
    shift
    if [[ $# -eq 0 ]]; then
      usage >&2
      exit 1
    fi
    monitor_cmd "$*"
    ;;
  screenshot)
    shift
    out="${1:?usage: nixos-vm-run screenshot <file>}"
    vncdo -s 127.0.0.1::5901 capture "$out"
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
