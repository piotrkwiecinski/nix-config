# The user aspect: walked once per host piotr is on (den/hosts.nix). Its
# `nixos` lands in that host; `homeManager` in piotr's home there.
# Host-specific home config is on each host's `piotr` child (den/hosts/).
{
  den.aspects.piotr = {
    nixos.imports = [ ../../modules/nixos/features/user-piotr.nix ];
  };
}
