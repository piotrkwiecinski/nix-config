# nix-config-private contributes flake-parts modules of this flake: they add
# secret values (each host's sops file) and private services to the same den
# aspects defined here (den.aspects.base, den.aspects.<host>, ...). See den/
# in that repo. The secrets themselves are declared where they are read.
#
# Without access to it, everything evaluates against the stub, hosts included
# (not deployable: no secret values, no private services):
#   nix flake check --override-input private-nix-config path:./private-stub
{ inputs, ... }:
{
  flake-file.inputs.private-nix-config = {
    url = "github:piotrkwiecinski/nix-config-private";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.sops-nix.follows = "sops-nix";
  };

  imports = [ (inputs.private-nix-config.flakeModules.den or { }) ];
}
