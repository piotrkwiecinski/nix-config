{ den, ... }:
{
  # Not a live target; kept so it still evaluates.
  den.hosts.x86_64-linux.homelab = {
    description = "Old desktop, not deployed";
    lanIp = "192.168.68.100";
    isWorkstation = true;
    users.piotr = { };
  };

  den.aspects.homelab.includes = [
    den.aspects.server
    den.aspects.desktop
  ];
}
