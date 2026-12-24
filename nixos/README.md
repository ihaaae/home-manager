# NixOS VM

`nixos-vm` is a NixOS 26.11 guest defined in this flake with Niri 26.04, Noctalia 5.6.0 and Noctalia Greeter 1.7.1. It runs with QEMU/KVM and VirtIO GPU with VirGL 3D acceleration. The host GPU remains available to Pop!_OS.

## Build and install the disk image

```bash
nix build .#nixos-vm-image
install -Dm644 result/nixos.qcow2 ~/.local/share/qemu/nixos-vm/nixos-vm.qcow2
```

The image is a 32 GiB qcow2 disk. Replacing the file resets the guest; changes made inside the guest persist in the disk until it is replaced.

## Run

```bash
nix run .#nixos-vm-run -- start
nix run .#nixos-vm-run -- status
nix run .#nixos-vm-run -- screenshot ~/Pictures/nixos-vm.png
nix run .#nixos-vm-run -- stop
```

The runner uses Nixpkgs QEMU, OVMF and Mesa, so no APT packages or administrator access are required. It needs read/write access to `/dev/kvm` and a DRI render node for VirGL. The default render node is `/dev/dri/renderD128`; set `NIXOS_VM_RENDER_NODE` to select another one. Niri 26.04 skips software EGL renderers, so the VM uses `virtio-vga-gl` with `egl-headless` instead of a plain virtio-gpu device.

`stop` sends an ACPI power button press, which NixOS logind handles as a clean poweroff. The Niri guest config disables Niri's own power-key handling so it does not suspend instead.

## Connect

- VNC: `127.0.0.1:5901`, no password, bound to localhost. Tunnel it over SSH from another machine.
- SSH: `ssh -p 2222 -i ~/.ssh/nixos-vm luke@127.0.0.1`. The public key is `nixos/nixos-vm.pub`; SSH password authentication is disabled.
- The guest user is `luke`. The image uses the placeholder test password for the first login; change it with `passwd`.
- QEMU monitor: `nix run .#nixos-vm-run -- monitor 'info status'`. The serial console log is `~/.local/share/qemu/nixos-vm/serial.log`.
- QEMU's `screendump` does not capture GL scanouts, so the `screenshot` command uses `vncdotool` over VNC instead.

## Update the guest

Edit `nixos/*.nix`, rebuild `.#nixos-vm-image`, and replace the disk image to create a fresh guest. Guest state, including Noctalia settings, stays in the qcow2 disk until it is replaced.
