# What every host and user gets.
{ den, lib, ... }:
{
  # Users get a Home Manager environment inside the host's NixOS config.
  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  den.schema.host.includes = [
    # networking.hostName from the host's name
    den.batteries.hostname
    # A user's own `nixos` content reaches the hosts the user is on (den#694:
    # explicit from 2027).
    den.batteries.user-aspects
  ];

  den.default.includes = [ den.aspects.base ];
}
