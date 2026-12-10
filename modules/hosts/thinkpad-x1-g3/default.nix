{ inputs, den, ... }:
{
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.hosts.x86_64-linux.thinkpad-x1-g3 = {
    description = "ThinkPad X1 Extreme Gen 3, the daily workstation";
    isWorkstation = true;
    users.piotr = { };
  };

  den.aspects.thinkpad-x1-g3 = {
    includes = [
      den.aspects.desktop
      den.aspects.hyprland
      den.aspects.cosmic
      den.aspects.home-cache
    ];

    nixos.imports = [
      inputs.disko.nixosModules.disko
      ./_disk-config.nix
      inputs.hardware.nixosModules.lenovo-thinkpad-x1-extreme-gen3
      ./_hardware-configuration.nix
    ];

    # piotr on this host only (home.nix has the rest of this home)
    piotr.includes = [
      den.aspects.mpv
      den.aspects.flake-auto-update
    ];
  };
}
