# Reusable aspects over the existing NixOS modules (the same files parts/
# modules.nix exports as nixosModules). Hosts pick them with `includes`
# instead of `imports = [ outputs.nixosModules.<name> ]`.
#
# A module moved fully into its aspect would drop the `imports` indirection,
# e.g. den.aspects.samba.nixos = { services.samba = ...; };
{
  den.aspects = {
    base.nixos.imports = [ ../../modules/nixos/base.nix ];

    server.nixos.imports = [ ../../modules/nixos/profiles/server.nix ];
    desktop.nixos.imports = [ ../../modules/nixos/profiles/desktop.nix ];
    rpi4.nixos.imports = [ ../../modules/nixos/profiles/rpi4.nix ];

    samba.nixos.imports = [ ../../modules/nixos/features/samba.nix ];
    home-cache.nixos.imports = [ ../../modules/nixos/features/home-cache.nix ];
    hyprland.nixos.imports = [ ../../modules/nixos/features/hyprland.nix ];
    cosmic.nixos.imports = [ ../../modules/nixos/features/cosmic.nix ];
    auto-rebuild.nixos.imports = [ ../../modules/nixos/features/auto-rebuild.nix ];
  };
}
