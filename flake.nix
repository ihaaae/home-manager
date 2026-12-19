{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, ... }:
    let
      makeHome = extraModules: home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        modules = [ ./home.nix ] ++ extraModules;
      };
      home = makeHome [ ];
      desktop = makeHome [ ./desktop.nix ];
    in {
      homeConfigurations = {
        "luke@a800" = home;
        "luke@h100" = home;
        "luke@3090" = home;
        "luke@pop-os" = desktop;
      };
    };
}
