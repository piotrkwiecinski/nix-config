{ den, lib, ... }:
{
  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  den.schema.host.includes = [
    den.batteries.hostname
    # Without it a user aspect's `nixos` reaches the host only through
    # den#694, which goes away in 2027.
    den.batteries.user-aspects
  ];

  den.default.includes = [ den.aspects.base ];
}
