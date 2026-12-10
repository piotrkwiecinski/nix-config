{ inputs, lib, ... }:
let
  modificationsDir = ../../overlays/modifications;
  modifications = lib.pipe (builtins.readDir modificationsDir) [
    builtins.attrNames
    (builtins.filter (n: n != "default.nix" && lib.hasSuffix ".nix" n))
    (map (f: import (modificationsDir + "/${f}")))
  ];
in
{
  flake-file.inputs = {
    nixpkgs-unstable-cuda.url = "github:NixOS/nixpkgs/nixos-unstable";
    emacs-overlay = {
      url = "github:nix-community/emacs-overlay";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    claude-code-overlay.url = "github:sadjow/claude-code-nix";
  };

  flake.overlays.default =
    final: prev:
    let
      pkgs-unstable = import inputs.nixpkgs-unstable {
        inherit (final.stdenv.hostPlatform) system;
        config.allowUnfree = true;
        overlays = [ inputs.emacs-overlay.overlays.default ];
      };
      pkgs-unstable-cuda = import inputs.nixpkgs-unstable-cuda {
        inherit (final.stdenv.hostPlatform) system;
        config.allowUnfree = true;
        config.cudaSupport = true;
      };
      claude-code = inputs.claude-code-overlay.packages.${final.stdenv.hostPlatform.system}.claude-code;
      magento-pkgs = { inherit (pkgs-unstable) magento-cache-clean; };
      additions = import ../../pkgs {
        pkgs = final;
        inherit pkgs-unstable;
      };
      unstable = {
        unstable = pkgs-unstable;
        unstable-cuda = pkgs-unstable-cuda;
      };
      base = additions // magento-pkgs // unstable // { inherit claude-code; };
    in
    base // (lib.composeManyExtensions modifications final (prev // base));
}
