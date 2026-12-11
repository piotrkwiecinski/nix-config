# flake.nix is generated from the `flake-file.inputs` modules declare:
# regenerate it with `nix run .#write-flake` (check-flake-file fails while stale).
{ inputs, ... }:
{
  imports = [
    (inputs.flake-file.flakeModules.dendritic or { })
    (inputs.den.flakeModules.dendritic or { })
  ];

  flake-file = {
    description = "NixOS configuration";

    inputs = {
      flake-file.url = "github:denful/flake-file";
      den.url = "github:denful/den";
      import-tree.url = "github:vic/import-tree";
      flake-parts = {
        url = "github:hercules-ci/flake-parts";
        inputs.nixpkgs-lib.follows = "nixpkgs";
      };
      systems.url = "github:nix-systems/default-linux";

      nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
      nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
      home-manager = {
        url = "github:nix-community/home-manager/release-26.11";
        inputs.nixpkgs.follows = "nixpkgs";
      };
      hardware.url = "github:nixos/nixos-hardware";
    };
  };

  systems = import inputs.systems;
}
