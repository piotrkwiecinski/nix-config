# What a host declaration (den.hosts.<system>.<name>) can say about itself,
# beyond den's own name/system/users.
{ config, lib, ... }:
{
  den.schema.host =
    { lib, ... }:
    {
      options = {
        lanIp = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Fixed LAN address (DHCP reservation on the home router), for the
            places that cannot use mDNS or the tailnet.
          '';
        };
        isWorkstation = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Interactive machine with a desktop session: its users get the workstation home.";
        };
      };
    };

  # `lan.<host>`: the LAN address of every host that has one, for aspects
  # that point at another host (the binary cache, local DNS, SSH config).
  _module.args.lan = lib.pipe config.den.hosts [
    lib.attrValues
    (lib.concatMap lib.attrValues)
    (lib.filter (host: host.lanIp != null))
    (map (host: lib.nameValuePair host.name host.lanIp))
    lib.listToAttrs
  ];
}
