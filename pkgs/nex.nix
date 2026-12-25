{ lib
, stdenv
, fetchurl
, autoPatchelfHook
, makeWrapper
, cairo
, fontconfig
, gdk-pixbuf
, glib
, graphene
, gsettings-desktop-schemas
, gst_all_1
, gtk4
, harfbuzz
, pango
, adwaita-icon-theme
, hicolor-icon-theme
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "nex";
  version = "0.4.0";

  src = fetchurl {
    url = "https://github.com/huacnlee/nex/releases/download/v${finalAttrs.version}/nex-linux-x86_64.tar.gz";
    hash = "sha256-99iWU8Tc5QBWJKAcAxM7b+0H9gHx26uG/4Up5JmJTxw=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    cairo
    fontconfig.lib
    glib
    graphene
    gtk4
    harfbuzz
    pango
    stdenv.cc.cc.lib
  ];

  runtimeDependencies = [
    gdk-pixbuf
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib $out/bin $out/share/applications $out/share/icons/hicolor/512x512/apps $out/share/metainfo
    cp -r . $out/lib/nex
    install -m644 com.huacnlee.nex.png $out/share/icons/hicolor/512x512/apps/com.huacnlee.nex.png
    install -m644 com.huacnlee.nex.metainfo.xml $out/share/metainfo/com.huacnlee.nex.metainfo.xml
    cat > $out/share/applications/com.huacnlee.nex.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=Nex
    Exec=$out/bin/nex
    Icon=com.huacnlee.nex
    StartupWMClass=com.huacnlee.nex
    Terminal=false
    Categories=System;TerminalEmulator;
    X-TerminalArgExec=-e
    X-TerminalArgDir=--working-directory=
    X-TerminalArgTitle=--title=
    X-TerminalArgAppId=--app-id=
    EOF
    makeWrapper $out/lib/nex/Nex $out/bin/nex \
      --prefix PATH : ${lib.makeBinPath [ fontconfig ]} \
      --set GDK_PIXBUF_MODULE_FILE "${gdk-pixbuf}/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache" \
      --set GSETTINGS_SCHEMA_DIR "${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas" \
      --prefix XDG_DATA_DIRS : "${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}:${adwaita-icon-theme}/share:${hicolor-icon-theme}/share:${gtk4}/share" \
      --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${lib.makeSearchPath "lib/gstreamer-1.0" [ gst_all_1.gstreamer gst_all_1.gst-plugins-base gst_all_1.gst-plugins-good ]}"
    ln -s $out/lib/nex/nexd $out/bin/nexd
    runHook postInstall
  '';

  meta = {
    description = "Cross-platform terminal for macOS, Windows and Linux";
    homepage = "https://github.com/huacnlee/nex";
    license = lib.licenses.mit;
    mainProgram = "nex";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
