# nix-config-private's flakeModules.den adds secret values and private
# services to the den aspects defined here. Without access to it:
#   --override-input private-nix-config path:./private-stub
{ inputs, ... }:
{
  flake-file.inputs.private-nix-config = {
    url = "github:piotrkwiecinski/nix-config-private";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.sops-nix.follows = "sops-nix";
  };

  imports = [ (inputs.private-nix-config.flakeModules.den or { }) ];
}
