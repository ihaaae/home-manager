commandPath:
{ pkgs, ... }:
let
  runner = pkgs.writeShellScript "amp-runner" ''
    set -eu
    source ${../activation/host.sh}
    exec "$HOME/.local/bin/amp" --no-tui --runner-id "$host" \
      --remote-control-terminal --remote-control-portals --amp-env
  '';
  common = {
    Restart = "on-failure";
    RestartSec = 5;
    Environment = "PATH=${commandPath}";
  };
in {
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
