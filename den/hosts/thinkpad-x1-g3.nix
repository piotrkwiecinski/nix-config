{ den, private, ... }:
{
  den.aspects.thinkpad-x1-g3 = {
    includes = [
      den.aspects.desktop
      den.aspects.hyprland
      den.aspects.cosmic
      den.aspects.home-cache
      # private NixOS modules, plus home modules for the host's users
      private.thinkpad-x1-g3
    ];
    nixos.imports = [ ../../hosts/thinkpad-x1-g3 ];

    # piotr on this host only
    piotr.homeManager.imports = [ ../../home/piotr/thinkpad-x1-g3.nix ];
  };
}
