# The flake is generated: every file under modules/ is a flake-parts module
# (import-tree), and inputs are declared with `flake-file.inputs` next to the
# module that uses them. After changing an input, regenerate flake.nix with
#
#   nix run .#write-flake
#
# `nix flake check` fails (check-flake-file) while flake.nix is stale.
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
