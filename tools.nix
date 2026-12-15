{ config, lib, pkgs, ... }:
let
  release = pkgs.fetchurl {
    url = "https://github.com/jdx/mise/releases/download/v2026.12.8/mise-v2026.12.8-linux-x64";
    executable = true;
    hash = "sha256-OgE5Cd2Q8QDA30uBpds/OvJ/hzGQ2ePnc/GjZ6cW7rM=";
  };
  # mise interprets any executable name other than 'mise' as a tool shim.
  mise = pkgs.runCommand "mise-2026.12.8" {} ''
    install -Dm755 ${release} "$out/bin/mise"
  '';
  tools = {
    python = "3.15.3";
    uv = "0.13.15";
    node = "26.15.0";
    pnpm = "12.29.0";
  };
  versions = lib.mapAttrsToList (name: version: "${name}@${version}") tools;
  installs = "${config.xdg.dataHome}/mise/installs";
  link = path: config.lib.file.mkOutOfStoreSymlink "${installs}/${path}";
in {
  xdg.configFile."mise/config.toml".source = (pkgs.formats.toml {}).generate "config.toml" { inherit tools; };
  home.activation.installTools = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    (cd "$HOME" && run ${mise}/bin/mise install ${lib.escapeShellArgs versions})
  '';

  # systemd and non-interactive commands do not run the interactive mise hook.
  home.file = {
    ".local/bin/mise".source = "${mise}/bin/mise";
    ".local/bin/uv".source = link "uv/${tools.uv}/.mise-bins/uv";
    ".local/bin/uvx".source = link "uv/${tools.uv}/.mise-bins/uvx";
    ".local/bin/node".source = link "node/${tools.node}/bin/node";
    ".local/bin/npm".source = link "node/${tools.node}/bin/npm";
    ".local/bin/npx".source = link "node/${tools.node}/bin/npx";
    ".local/bin/pnpm".source = link "pnpm/${tools.pnpm}/pnpm";
    ".local/bin/python".source = link "python/${tools.python}/bin/python";
    ".local/bin/python3".source = link "python/${tools.python}/bin/python3";
  };
}
