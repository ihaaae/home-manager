commandPath:
{ pkgs, pi, rex, ... }:
let
  system = pkgs.stdenv.hostPlatform.system;
  piPackage = pi.packages.${system}.default;
  rexPackage = rex.packages.${system}.default;
  runner = pkgs.writeShellScript "amp-runner" ''
    set -eu
    host=$(hostname -s)
    host=''${host,,}
    exec "$HOME/.local/bin/amp" --no-tui --runner-id "$host" \
      --remote-control-terminal --remote-control-portals --amp-env
  '';
  common = {
    Restart = "on-failure";
    RestartSec = 5;
    Environment = "PATH=${commandPath}";
  };
in {
  # Keep the same entry points for clients that don't load the Nix profile.
  home.file.".local/bin/pi".source = "${piPackage}/bin/pi";
  home.file.".local/bin/rex".source = "${rexPackage}/bin/rex";

  # No WantedBy: remote access requires explicit opt-in.
  systemd.user.services.amp-runner = {
    Unit = {
      Description = "Amp remote runner";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
      ConditionFileIsExecutable = "%h/.local/bin/amp";
    };
    Service = common // { WorkingDirectory = "%h"; ExecStart = runner; };
  };
  systemd.user.services.rex = {
    Unit = {
      Description = "Rex personal server over Tailscale";
      ConditionFileIsExecutable = "%h/.local/bin/rex";
    };
    Service = common // {
      ExecStart = "%h/.local/bin/rex server run --extra-listen tailnet://:7297 --tailnet-allow-identified";
    };
  };
}
