# Installer ISO: a plain nixosSystem next to the den hosts (no users, no base).
{ inputs, self, ... }:
{
  flake.nixosConfigurations.iso = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-graphical-gnome.nix"
      { nixpkgs.overlays = [ self.overlays.default ]; }
      ../hosts/iso/_configuration.nix
    ];
  };
}
