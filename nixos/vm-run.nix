{ pkgs }:
let
  script = builtins.replaceStrings
    [ "@qemu@" "@ovmf-code@" "@ovmf-vars@" "@mesa@" ]
    [
      "${pkgs.qemu_kvm}/bin/qemu-system-x86_64"
      "${pkgs.OVMF.firmware}"
      "${pkgs.OVMF.variables}"
      "${pkgs.mesa}"
    ]
    (builtins.readFile ./run-vm.sh);
in
pkgs.writeShellApplication {
  name = "nixos-vm-run";
  runtimeInputs = [ pkgs.coreutils pkgs.socat pkgs.vncdotool ];
  text = script;
}
