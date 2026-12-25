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
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, pi, rex, ... }:
    let
      makeHome = { systemDirenv ? false, extraModules ? [] }: home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        extraSpecialArgs = { inherit pi rex systemDirenv; isNixOS = false; };
        modules = [ ./home.nix ./ubuntu.nix ] ++ extraModules;
      };
      home = makeHome {};
    in {
      homeConfigurations = {
        "luke@a800" = home;
        "luke@h100" = home;
        "luke@3090" = home;
        "luke@pop-os" = makeHome {
          systemDirenv = true;
          extraModules = [ ./desktop ./desktop/inkling.nix ./desktop/niri.nix ];
        };
      };
      # Shared user environment for NixOS hosts using the Home Manager NixOS module.
      homeModules.shared = { ... }: {
        imports = [ ./home.nix ];
        _module.args = { inherit pi rex; isNixOS = true; systemDirenv = false; };
      };
    };
}
