{ config, lib, pkgs, modulesPath, ... }:
{
  imports = [
    "${modulesPath}/profiles/qemu-guest.nix"
  ];

  system.stateVersion = "26.11";
  networking.hostName = "nixos-vm";
  time.timeZone = "Asia/Shanghai";
  i18n.defaultLocale = "en_US.UTF-8";

  boot.loader.grub.device = "nodev";
  boot.loader.grub.efiSupport = true;
  boot.loader.grub.efiInstallAsRemovable = true;
  boot.loader.timeout = 0;
  boot.growPartition = true;
  boot.kernelParams = [ "console=ttyS0" ];

  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
    autoResize = true;
  };
  fileSystems."/boot" = {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
  };

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  environment.systemPackages = with pkgs; [
    adwaita-icon-theme
    foot
    git
    nautilus
    playerctl
    vim
    xwayland-satellite
  ];
  environment.sessionVariables = {
    XCURSOR_THEME = "Adwaita";
    XCURSOR_SIZE = "24";
  };

  hardware.graphics.enable = true;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  services.qemuGuest.enable = true;

  users.users.luke = {
    isNormalUser = true;
    description = "Luke";
    extraGroups = [ "wheel" "networkmanager" "video" "render" "audio" "input" ];
    # The VM is only reachable locally; change it with passwd after first login.
    initialHashedPassword = "$6$KhctMMnBc629GV2s$2q9VZyhsLNVTf.H97ylLZavNzi7JnzdrmfD0GklhyVvAfP1bR0nO4OA3pVwrVfxWphrYJ2a87wd6V9gLq9TJK1";
    openssh.authorizedKeys.keyFiles = [ ./nixos-vm.pub ];
  };

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    dejavu_fonts
  ];

  programs.niri.enable = true;
  programs.noctalia = {
    enable = true;
    recommendedServices.enable = true;
  };
  services.displayManager.noctalia-greeter = {
    enable = true;
    cursorTheme = {
      package = pkgs.adwaita-icon-theme;
      name = "Adwaita";
    };
    settings = {
      session.default = "niri";
      keyboard.layout = "us";
    };
  };
  systemd.user.services.niri.environment = {
    XCURSOR_THEME = "Adwaita";
    XCURSOR_SIZE = "24";
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    users.luke = import ./guest-home.nix;
  };

  system.build.qcow2 = import "${modulesPath}/../lib/make-disk-image.nix" {
    inherit config lib pkgs;
    diskSize = 32768;
    format = "qcow2";
    partitionTableType = "efi";
    copyChannel = false;
    memSize = 2048;
  };
}
