# nix-config-private contributes flake-parts modules of this flake: they add
# its secrets and private services to the same den aspects defined here
# (den.aspects.base, den.aspects.<host>, ...). See den/ in that repo.
#
# Without access to it, the rest of the flake (dev shell, packages, checks,
# ISO) evaluates against the empty stub; the hosts need the real thing:
#   nix flake check --override-input private-nix-config path:./private-stub
{ inputs, ... }:
{
  flake-file.inputs = {
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    private-nix-config = {
      url = "github:piotrkwiecinski/nix-config-private";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.sops-nix.follows = "sops-nix";
    };
  };

  imports = [ (inputs.private-nix-config.flakeModules.den or { }) ];
}
