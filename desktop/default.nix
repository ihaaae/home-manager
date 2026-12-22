{ config, lib, pkgs, monstar, ... }:
let
  proxy = { host = "127.0.0.1"; port = 2081; };
  proxyUrl = "http://${proxy.host}:${toString proxy.port}";
  bypass = "localhost,127.0.0.1,::1,.ts.net";
  terminal = monstar.packages.${pkgs.stdenv.hostPlatform.system}.default;
  desktopEntry = "applications/dev.rockorager.monstar.desktop";
  icon = "icons/hicolor/scalable/apps/dev.rockorager.monstar.svg";
in
{
  home.packages = [ terminal ];

  xdg.configFile."monstar/config".text = "theme = Rose Pine\n";

  systemd.user.services.xremap = {
    Unit = {
      Description = "Keychron K3 Max shortcuts for COSMIC";
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "XDG_CURRENT_DESKTOP=COSMIC";
    };
    Service = {
      ExecStart = "${pkgs.xremap}/bin/xremap --desktop cosmic --watch=device --device 'Keychron K3 Max Keyboard' --no-window-logging --allow-launch false ${./xremap.yml}";
      # xremap prints a mode change on every Command press and release.
      StandardOutput = "null";
      StandardError = "journal";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # COSMIC requires workspace_mode even when using its default.
  xdg.configFile."cosmic/com.system76.CosmicComp/v1/workspaces".text = ''
    (workspace_mode: OutputBound, workspace_wraparound: false)
  '';

  xdg.configFile."cosmic/com.system76.CosmicSettings.Shortcuts/v1/system_actions".text = ''
    { Terminal: "${terminal}/bin/monstar" }
  '';

  # Keep mimeapps.list writable for other defaults set through COSMIC Settings.
  home.activation.defaultTerminal = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${pkgs.xdg-utils}/bin/xdg-mime default ${baseNameOf desktopEntry} \
      x-scheme-handler/terminal application/x-terminal-emulator
  '';

  # Keep workstation jobs running while COSMIC turns off the display.
  xdg.configFile."cosmic/com.system76.CosmicIdle/v1/suspend_on_ac_time".text = "None";

  # Pop!_OS loads user rules before its Latin defaults and JP-first CJK list.
  xdg.configFile."fontconfig/conf.d/50-cjk.conf".text = let
    fallback = family: latin: cjk: let
      regional = lang: region: ''
        <match>
          <test name="lang" compare="contains"><string>${lang}</string></test>
          <test name="family"><string>${cjk} SC</string></test>
          <edit name="family" mode="prepend" binding="weak"><string>${cjk} ${region}</string></edit>
        </match>
      '';
    in ''
      <alias>
        <family>${family}</family>
        <prefer>
          <family>${latin}</family>
          <family>${cjk} SC</family>
        </prefer>
      </alias>
      ${regional "ja" "JP"}
      ${regional "ko" "KR"}
      ${regional "zh-hant" "TC"}
      ${regional "zh-tw" "TC"}
      ${regional "zh-mo" "TC"}
      ${regional "zh-hk" "HK"}
    '';
  in ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
    <fontconfig>
      ${fallback "sans-serif" "Noto Sans" "Noto Sans CJK"}
      ${fallback "serif" "Noto Serif" "Noto Serif CJK"}
      ${fallback "monospace" "DejaVu Sans Mono" "Noto Sans Mono CJK"}
    </fontconfig>
  '';

  # Flatpak exposes host fonts, but not the Nix store behind our config symlink.
  home.activation.flatpakFonts = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if [[ -x /usr/bin/flatpak ]]; then
      apps=$(/usr/bin/flatpak list --app --columns=application)
      rule=home-files/.config/fontconfig/conf.d/50-cjk.conf
      for app in $apps; do
        target="$HOME/.var/app/$app/config/fontconfig/conf.d/50-home-manager-cjk.conf"
        # Never follow sandbox-controlled links or replace local customizations.
        if [[ $(realpath -m "$target") != "$target" || -L $target ]]; then
          echo "Skipping linked Flatpak font configuration: $target" >&2
          continue
        fi
        if [[ -e $target ]]; then
          if [[ ! -f $target ]]; then
            echo "Skipping non-file: $target" >&2
            continue
          fi
          if cmp -s "$newGenPath/$rule" "$target"; then continue; fi
          if [[ -z ''${oldGenPath:-} ]] || ! cmp -s "$oldGenPath/$rule" "$target"; then
            echo "Keeping locally modified font configuration: $target" >&2
            continue
          fi
        fi
        run install -DT -m 644 "$newGenPath/$rule" "$target"
      done
    fi
  '';

  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    # Keep a matching GTK input module for Nix Emacs, not a second daemon.
    package = lib.mkForce pkgs.fcitx5-gtk;
    fcitx5 = {
      waylandFrontend = true;
      settings.inputMethod = {
        GroupOrder."0" = "Default";
        "Groups/0" = {
          Name = "Default";
          "Default Layout" = "us";
          DefaultIM = "rime";
        };
        "Groups/0/Items/0".Name = "keyboard-us";
        "Groups/0/Items/1".Name = "rime";
      };
    };
  };
  systemd.user.services.fcitx5-daemon.Service.ExecStart = lib.mkForce "/usr/bin/fcitx5";
  # Let Ubuntu's Qt applications discover their own input plugins.
  home.sessionSearchVariables.QT_PLUGIN_PATH = lib.mkForce [ ];

  # Desktop launchers can start applications without sourcing the login shell.
  systemd.user.sessionVariables = config.i18n.inputMethod.fcitx5.sessionVariables // {
    http_proxy = proxyUrl;
    https_proxy = proxyUrl;
    all_proxy = proxyUrl;
    no_proxy = bypass;
    HTTP_PROXY = proxyUrl;
    HTTPS_PROXY = proxyUrl;
    ALL_PROXY = proxyUrl;
    NO_PROXY = bypass;
  };

  dconf.settings = {
    "system/proxy" = {
      mode = "manual";
      ignore-hosts = [ "localhost" "127.0.0.0/8" "::1" "*.ts.net" ];
    };
    "system/proxy/http" = proxy;
    "system/proxy/https" = proxy;
    "system/proxy/socks" = proxy;
  };

  xdg.dataFile = lib.genAttrs [
    "default.custom.yaml" "flypy.schema.yaml" "flypydz.dict.yaml" "flypydz.schema.yaml"
    "flypy_sys.txt" "flypy_top.txt" "flypy_full全码字.txt"
    "rime.lua" "lua/calculator_translator.lua" "lua/OJC/add_word.lua" "lua/OJC/add_word_filter.lua"
  ] (file: {
    target = "fcitx5/rime/${file}";
    source = ./flypy + "/${file}";
  }) // {
    # COSMIC searches neither the Nix profile's bin nor its share directory.
    ${icon}.source = "${terminal}/share/${icon}";
    ${desktopEntry}.source = pkgs.runCommand "monstar.desktop" { } ''
      substitute ${terminal}/share/${desktopEntry} "$out" \
        --replace-fail 'Exec=monstar' 'Exec=${terminal}/bin/monstar'
    '';
  };

  # Compare project versions, since Rime rewrites the local prism index.
  home.extraBuilderCommands = ''
    ln -s ${./flypy} "$out/flypy"
  '';

  home.activation.installFlypy = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    rime=${config.xdg.dataHome}/fcitx5/rime
    previous="''${oldGenPath:-$newGenPath}/flypy"
    current="$newGenPath/flypy"
    run mkdir -p -m 700 "$rime" "$rime/build"

    # Lua writes directly to this file. Never put its local edits in the store.
    words="$rime/flypy_user.txt"
    if [[ ! -e $words && ! -L $words ]]; then
      run install -m 600 "$current/flypy_user.txt" "$words"
    elif [[ -f $previous/flypy_user.txt ]] && ! cmp -s "$previous/flypy_user.txt" "$current/flypy_user.txt"; then
      merged=$(mktemp "$rime/.flypy_user.XXXXXX")
      if ! ${pkgs.git}/bin/git merge-file -p "$words" "$previous/flypy_user.txt" "$current/flypy_user.txt" > "$merged"; then
        rm -f "$merged"
        echo "Cannot merge Flypy changes. Back up $words, copy $current/flypy_user.txt there, retry activation, then restore your local entries." >&2
        exit 1
      fi
      run mv -T "$merged" "$words"
      rm -f "$merged"
    fi

    for file in build/flypy.{prism,reverse,table}.bin; do
      if [[ ! -e $rime/$file ]] || ! cmp -s "$previous/$file" "$current/$file"; then
        run install -m 600 "$current/$file" "$rime/$file"
      fi
    done
  '';
}
