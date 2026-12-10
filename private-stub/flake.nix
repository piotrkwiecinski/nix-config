# Stands in for nix-config-private when it cannot be fetched (no token, CI):
#   --override-input private-nix-config path:./private-stub
# Every output evaluates, hosts included: their secrets are declared in this
# repo, and only the values come from the private one, so here they point at
# an empty placeholder sops file. Nothing evaluated this way is deployable.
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
