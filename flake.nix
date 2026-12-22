{
  description = "LibreWolf chrome, preferences and shortcut migration for firefox-rice";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager.url = "github:nix-community/home-manager/release-26.11";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    { nixpkgs, home-manager, ... }:
    let
      homeModule = import ./nix/home-module.nix;
      mkChecks = import ./nix/checks.nix;
      forLinux = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ];
    in
    {
      homeModules.default = homeModule;
      lib.mkChecks = mkChecks;
      packages = forLinux (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.callPackage ./nix/package.nix { };
          vm-test = import ./nix/vm-test.nix { inherit pkgs home-manager homeModule; };
        }
      );
      checks = forLinux (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        mkChecks { inherit pkgs; } // {
          home-manager = import ./nix/check-home.nix { inherit pkgs home-manager homeModule; };
        }
      );
    };
}
