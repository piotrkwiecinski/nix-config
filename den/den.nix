# Den entry point: every file under den/ is a flake-parts module, loaded by
# import-tree from flake.nix. Hosts and users are declared in hosts.nix,
# their configuration lives in aspects (den/aspects/, den/hosts/).
#
# Migration state: the NixOS and Home Manager modules under modules/, hosts/
# and home/ are still plain modules. Aspects pull them in with `imports`, so
# they keep taking `inputs` and `outputs` as specialArgs until they move into
# aspects of their own.
{
  inputs,
  self,
  lib,
  den,
  ...
}:
{
  imports = [
    inputs.den.flakeModule
    # Aspects from nix-config-private, as `private.<name>` (its den.nix).
    (inputs.den.namespace "private" [ inputs.private-nix-config ])
  ];

  # Legacy modules use `inputs` inside `imports` (nixos-hardware, disko, the
  # sd-image module), which `_module.args` cannot serve: it has to be a
  # specialArg, as mkHost passed it.
  den.schema.host.instantiate =
    args:
    inputs.nixpkgs.lib.nixosSystem (
      args
      // {
        specialArgs = (args.specialArgs or { }) // {
          inherit inputs;
          outputs = self;
        };
      }
    );

  # Users get a Home Manager environment (den's homeManager battery imports
  # the home-manager NixOS module; base.nix still sets its options).
  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  # What mkHost added to every host.
  den.default.includes = [
    den.aspects.base
    den.ful.private.base
  ];
}
