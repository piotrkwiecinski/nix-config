# Shared by every host (den.default includes it). Profiles and hosts only add
# on top of this.
{ inputs, self, ... }:
{
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.base.nixos =
    {
      config,
      lib,
      ...
    }:
    let
      # GitHub token for the private flake inputs (`access-tokens = github.com=...`),
      # on hosts whose sops file carries it.
      accessTokens = config.sops.secrets."nix-access-tokens" or null;
    in
    {
      # Every host can declare the secrets it reads (`sops.secrets.<name> = { }`);
      # nix-config-private supplies each host's sops file and the values.
      imports = [ inputs.sops-nix.nixosModules.sops ];

      nixpkgs = {
        config.allowUnfree = true;
        overlays = [
          self.overlays.default
        ];
      };

      # One pkgs instance for system and home: home-manager would otherwise
      # re-import nixpkgs (and the unstable/cuda sets the overlay pulls in).
      home-manager = {
        useGlobalPkgs = true;
        backupFileExtension = "backup";
      };

      nix = {
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          auto-optimise-store = true;
          trusted-users = [
            "root"
            "piotr"
          ];
          extra-substituters = [ "https://nix-community.cachix.org" ];
          extra-trusted-public-keys = [
            "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          ];
        };
        # Flakes only; nixosSystem already pins the nixpkgs registry entry and
        # NIX_PATH to this flake's nixpkgs.
        channel.enable = false;
        extraOptions = lib.mkIf (accessTokens != null) "!include ${accessTokens.path}";
        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 7d";
        };
      };

      time.timeZone = "Europe/Rome";
      i18n.defaultLocale = "en_GB.UTF-8";

      networking.networkmanager.enable = true;

      services.openssh = {
        enable = true;
        settings = {
          PermitRootLogin = "no";
          PasswordAuthentication = false;
          # With UsePAM this would still accept passwords via PAM
          KbdInteractiveAuthentication = false;
        };
      };

      # resolved is the system resolver; tailscale adds MagicDNS as a split-DNS
      # route for the tailnet. mDNS stays with avahi.
      services.resolved = {
        enable = true;
        settings.Resolve = {
          MulticastDNS = false;
          LLMNR = false;
          DNSSEC = false;
        };
      };

      services.tailscale = {
        enable = true;
        openFirewall = true;
        # In the default mode ("on") tailscaled jumps INPUT to its ts-input chain
        # ahead of nixos-fw, and that chain accepts everything on tailscale0, so
        # the per-port rules below never apply. nodivert keeps its chains but
        # leaves the jumps out; no host routes subnets or is an exit node, so
        # nothing needs its forward rules.
        extraSetFlags = [ "--netfilter-mode=nodivert" ];
      };

      # The tailnet is not trusted wholesale: every device on it (phones too) would
      # reach every port. Ports open everywhere (SSH, Samba, 80/443) stay
      # reachable; hosts add what they serve only to the tailnet. nginx vhosts on
      # ports other than 80/443 are the tailnet ones, so those open here.
      # Tailscale Services (svc:*) are answered by tailscaled itself and need no
      # port.
      networking.firewall.interfaces.tailscale0.allowedTCPPorts =
        lib.pipe config.services.nginx.virtualHosts
          [
            lib.attrValues
            (lib.concatMap (v: map (l: l.port) v.listen))
            (lib.filter (p: p != null && p != 80 && p != 443))
            lib.unique
          ];
    };
}
