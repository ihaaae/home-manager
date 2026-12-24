{ ... }:
{
  home.username = "luke";
  home.homeDirectory = "/home/luke";
  home.stateVersion = "26.11";

  xdg.configFile."niri/config.kdl".source = ./niri-config.kdl;
}
