{ lib, ... }:
{
  programs.home-manager.enable = true;
  nix.assumeXdg = true;
  xdg.configFile."nix/nix.conf".source = ./nix.conf;
  home.activation.checkSystemTools = lib.hm.dag.entryBefore [ "writeBoundary" ] ''
    /bin/bash ${./activation/check-tools.sh}
  '';
}
