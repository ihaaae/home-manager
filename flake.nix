{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    monstar = {
      url = "github:rockorager/monstar/v1.5.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    emacs-config = {
      url = "github:ihaaae/emacs.d";
      flake = false;
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, emacs-config, monstar, ... }:
    let
      makeHome = extraModules: home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        extraSpecialArgs = { inherit emacs-config monstar; };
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
