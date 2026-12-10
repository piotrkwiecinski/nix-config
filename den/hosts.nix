# Every machine and who logs in to it. Each host gets an aspect of the same
# name (den/hosts/<host>.nix) and becomes nixosConfigurations.<host>.
{
  den.hosts = {
    x86_64-linux = {
      thinkpad-x1-g3.users.piotr = { };
      # Not a live target; kept so it still evaluates.
      homelab.users.piotr = { };
    };
    aarch64-linux = {
      homeserver.users.piotr = { };
      homerpilab.users.piotr = { };
    };
  };
}
