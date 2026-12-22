{ config, lib, pkgs, ... }:
let
  tools = {
    python = "3.15.3";
    uv = "0.13.15";
    node = "26.15.0";
    pnpm = "12.29.0";
  };
  versions = lib.mapAttrsToList (name: version: "${name}@${version}") tools;
in {
  xdg.configFile."mise/config.toml".source = (pkgs.formats.toml {}).generate "config.toml" { inherit tools; };
  home.activation.installTools = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    (
      cd "$HOME"
      mise="$HOME/.local/bin/mise"
      # Even an exact `mise install` can contact upstream for installed tools.
      missing=()
      for tool in ${lib.escapeShellArgs versions}; do
        "$mise" where "$tool" >/dev/null 2>&1 || missing+=("$tool")
      done
      if (( ''${#missing[@]} )); then
        run "$mise" install "''${missing[@]}"
      fi
      run "$mise" reshim
    )
  '';

  # Existing services invoke uv directly, outside the shell's shims.
  home.file.".local/bin/uv".source = config.lib.file.mkOutOfStoreSymlink
    "${config.xdg.dataHome}/mise/installs/uv/${tools.uv}/.mise-bins/uv";
}
