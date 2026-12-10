{ den, ... }:
{
  den.aspects.homelab = {
    includes = [
      den.aspects.server
      den.aspects.desktop
    ];
    nixos.imports = [ ../../hosts/homelab ];
    piotr.homeManager.imports = [ ../../home/piotr/homelab.nix ];
  };
}
