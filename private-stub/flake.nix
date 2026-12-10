# Stands in for nix-config-private when it cannot be fetched (no token, CI):
#   --override-input private-nix-config path:./private-stub
# The flake then evaluates without the private den modules: dev shell,
# packages, checks, formatter and the ISO work; the four hosts do not, since
# their configs read secrets only the private repo declares.
{
  outputs = _: {
    flakeModules.den = { };
  };
}
