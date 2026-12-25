{ config, lib, pkgs, ... }:
let
  proxy = { host = "127.0.0.1"; port = 2081; };
  proxyUrl = "http://${proxy.host}:${toString proxy.port}";
  bypass = "localhost,127.0.0.1,::1,.ts.net";
in
{
  # Set the default terminal without replacing MIME defaults managed elsewhere.
  home.activation.defaultTerminal = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${pkgs.xdg-utils}/bin/xdg-mime default com.huacnlee.nex.desktop \
      x-scheme-handler/terminal application/x-terminal-emulator
  '';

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
    # Keep a matching GTK input module for Nix applications, not a second daemon.
    package = lib.mkForce pkgs.fcitx5-gtk;
    fcitx5 = {
      waylandFrontend = true;
      settings = {
        inputMethod = {
          GroupOrder."0" = "Default";
          "Groups/0" = {
            Name = "Default";
            "Default Layout" = "us";
            DefaultIM = "rime";
          };
          "Groups/0/Items/0".Name = "keyboard-us";
          "Groups/0/Items/1".Name = "rime";
        };
        addons.classicui.globalSection = {
          Theme = "lamb";
          # Squirrel's 16pt PingFang SC maps to 12pt at 96 DPI; Noto Sans CJK SC is the local sans-serif.
          Font = "Noto Sans CJK SC 12";
          MenuFont = "Noto Sans CJK SC 12";
        };
      };
      themes.lamb.theme = ./fcitx5/lamb/theme.conf;
    };
  };
  xdg.dataFile."fcitx5/themes/lamb/panel.png".source = ./fcitx5/lamb/panel.png;
  xdg.dataFile."fcitx5/themes/lamb/highlight.png".source = ./fcitx5/lamb/highlight.png;
  systemd.user.services.fcitx5-daemon.Service.ExecStart = lib.mkForce "/usr/bin/fcitx5";
  # Let Ubuntu's Qt applications discover their own input plugins.
  home.sessionSearchVariables.QT_PLUGIN_PATH = lib.mkForce [ ];

  # Clone the standalone Rime configuration once. Fetch before linkGeneration
  # removes old managed files; a failed clone must leave existing config intact.
  home.activation.cloneRime = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    rimeDir="$HOME/.local/share/fcitx5/rime"
    rimeClone=
    if [[ ! -v DRY_RUN && ! -L "$rimeDir" && ! -e "$rimeDir/.git" ]] &&
       [[ ! -e "$rimeDir/flypy.schema.yaml" ||
          ( -v oldGenPath && -L "$oldGenPath/home-files/.local/share/fcitx5/rime/flypy.schema.yaml" ) ]]; then
      rimeClone=$(mktemp -d "$HOME/.rime-clone.XXXXXXXX")
      if ! /usr/bin/gh repo clone ihaaae/rime "$rimeClone"; then
        rm -rf "$rimeClone"
        exit 1
      fi
    fi
  '';
  home.activation.installRime = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if [[ -n "$rimeClone" ]]; then
      # Preserve runtime indexes, personal dictionaries and other local files.
      run mkdir -p -m 700 "$rimeDir"
      run cp -R --update=none "$rimeClone/." "$rimeDir/"
      run rm -rf "$rimeClone"
    fi
  '';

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
}
