{ den, ... }:
{
  den.hosts.aarch64-linux.homerpilab = {
    description = "Raspberry Pi 4B: the home binary cache and CI";
    lanIp = "192.168.68.109";
    users.piotr = { };
  };

  den.aspects.homerpilab.includes = [
    den.aspects.rpi4
    den.aspects.samba
    den.aspects.home-cache
    den.aspects.auto-rebuild
  ];
}
