{ den, private, ... }:
{
  den.aspects.homerpilab = {
    includes = [
      den.aspects.rpi4
      den.aspects.samba
      den.aspects.home-cache
      den.aspects.auto-rebuild
      # sops secrets, home Wi-Fi, shares and the nixbot CI
      private.homerpilab
    ];
    nixos.imports = [ ../../hosts/homerpilab ];
    piotr.homeManager.imports = [ ../../home/piotr/homerpilab.nix ];
  };
}
