{ den, private, ... }:
{
  den.aspects.homeserver = {
    includes = [
      den.aspects.rpi4
      den.aspects.samba
      den.aspects.home-cache
      den.aspects.auto-rebuild
      private.homeserver
    ];
    nixos.imports = [ ../../hosts/homeserver ];
    piotr.homeManager.imports = [ ../../home/piotr/homeserver.nix ];
  };
}
