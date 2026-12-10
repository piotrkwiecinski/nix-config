{ den, ... }:
{
  den.hosts.aarch64-linux.homeserver = {
    description = "Raspberry Pi 4B: home services behind nginx, Forgejo, backups";
    lanIp = "192.168.68.105";
    users.piotr = { };
  };

  den.aspects.homeserver.includes = [
    den.aspects.rpi4
    den.aspects.samba
    den.aspects.home-cache
    den.aspects.auto-rebuild
  ];
}
