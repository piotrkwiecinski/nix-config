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

  # The `lan` module argument: lan.<host> is that host's lanIp.
  _module.args.lan = lib.pipe config.den.hosts [
    lib.attrValues
    (lib.concatMap lib.attrValues)
    (lib.filter (host: host.lanIp != null))
    (map (host: lib.nameValuePair host.name host.lanIp))
    lib.listToAttrs
  ];
}
