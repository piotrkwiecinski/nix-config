# Stands in for nix-config-private (--override-input). Hosts evaluate against
# a placeholder sops file, so nothing built this way is deployable.
{
  outputs = _: {
    flakeModules.den = {
      den.aspects.base.nixos.sops = {
        defaultSopsFile = "/dev/null";
        validateSopsFiles = false;
      };
    };
  };
}
