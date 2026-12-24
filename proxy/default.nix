{ lib, pkgs, isNixOS ? false, ... }:
let
  config = "%h/.config/sing-box/config.json";
  subscription = "%h/.config/sing-box/subscription";
  common = {
    UMask = "0077";
    StateDirectory = "sing-box";
    StateDirectoryMode = "0700";
    WorkingDirectory = "%S/sing-box";
    UnsetEnvironment = "http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY";
  };
in {
  systemd.user.services.sing-box = {
    Unit = {
      Description = "Personal sing-box proxy";
      ConditionPathExists = config;
    };
    Service = common // {
      ExecStart = "${pkgs.sing-box}/bin/sing-box run -c ${config}";
      ExecReload = "${pkgs.coreutils}/bin/kill -HUP $MAINPID";
      Restart = "on-failure";
      RestartSec = 10;
      StandardOutput = "null";
      StandardError = "null";
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.sing-box-update = {
    Unit = {
      Description = "Refresh personal sing-box nodes";
      ConditionPathExists = subscription;
      After = [ "sing-box.service" ];
    };
    Service = common // {
      Type = "oneshot";
      Environment = "PATH=${pkgs.lib.makeBinPath [ pkgs.curl pkgs.sing-box ]}"
        + lib.optionalString isNixOS " SYSTEMCTL=${pkgs.systemd}/bin/systemctl";
      ExecStart = "${pkgs.python3}/bin/python3 ${./update.py} --apply";
    };
  };

  systemd.user.timers.sing-box-update = {
    Unit.Description = "Check sing-box subscription every six hours";
    Unit.ConditionPathExists = subscription;
    Timer = {
      OnCalendar = "*-*-* 00,06,12,18:00:00";
      RandomizedDelaySec = "5min";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
