{
  den.aspects.homelab.nixos =
    { pkgs, ... }:
    {
      imports = [
        ./_hardware-configuration.nix
      ];

      boot.kernelPackages = pkgs.linuxPackages;
      boot.loader.grub.enable = true;
      boot.loader.grub.device = "/dev/sda";

      virtualisation.docker.enable = true;
      users.groups.docker.members = [ "piotr" ];

      # Reinstalled on the HDD, so this starts from the current release
      system.stateVersion = "26.05";
    };
}
