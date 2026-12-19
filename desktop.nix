{ ... }:
let
  proxy = { host = "127.0.0.1"; port = 2081; };
  proxyUrl = "http://${proxy.host}:${toString proxy.port}";
  bypass = "localhost,127.0.0.1,::1,.ts.net,.tailscale.com";
in
{
  # Desktop launchers can start applications without sourcing the login shell.
  systemd.user.sessionVariables = {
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
      ignore-hosts = [ "localhost" "127.0.0.0/8" "::1" "*.ts.net" "*.tailscale.com" ];
    };
    "system/proxy/http" = proxy;
    "system/proxy/https" = proxy;
    "system/proxy/socks" = proxy;
  };
}
