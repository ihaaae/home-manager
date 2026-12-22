{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    pi = {
      url = "github:earendil-works/pi/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    monstar = {
      url = "github:rockorager/monstar/v1.5.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, monstar, pi, rex, ... }:
    let
      makeHome = { wayland ? false, systemDirenv ? false, extraModules ? [] }: home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        extraSpecialArgs = { inherit monstar pi rex wayland systemDirenv; };
        modules = [ ./home.nix ] ++ extraModules;
      };
      home = makeHome {};
    in {
      homeConfigurations = {
        "luke@a800" = home;
        "luke@h100" = home;
        "luke@3090" = home;
        "luke@pop-os" = makeHome {
          wayland = true;
          systemDirenv = true;
          extraModules = [ ./desktop ./desktop/inkling.nix ];
        };
      };
    };
}
