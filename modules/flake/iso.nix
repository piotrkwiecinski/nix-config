# Not a den host: no users and no base aspect.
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
