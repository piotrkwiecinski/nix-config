# Binary cache on homerpilab. The host that sets homeCache.server.enable
# (homerpilab) serves its store with Harmonia on port 5000, open on the LAN
# and the tailnet. Every other host importing this module substitutes from
# it at its LAN address first and over Tailscale second, so it works with
# either one down. Away from home the LAN entry fails within connect-timeout
# and Nix moves on to the next cache.
#
# The LAN entry is an IP, not homerpilab.local: Nix resolves host names with
# only `files dns` (no nss-mdns), so the mDNS name never resolves for it.
#
# The LAN can fetch any store path whose hash it knows; Harmonia cannot list
# the store.
#
# The signing key keeps the name `homeserver-cache` so paths already signed
# with it stay valid.
{ lan, ... }:
{
  den.aspects.home-cache.nixos =
    { config, lib, ... }:
    let
      # Host name and LAN address the other hosts reach the cache at
      server = "homerpilab";
      lanAddress = lan.${server};
      isServer = config.homeCache.server.enable;
    in
    {
      options.homeCache.server.enable = lib.mkEnableOption "serving this host's store as the home binary cache";

      config = lib.mkMerge [
        (lib.mkIf isServer {
          # value from nix-config-private
          sops.secrets.harmonia-signing-key = { };

          # Static user so the sops secret can be owned by it before harmonia starts
          users.users.harmonia = {
            isSystemUser = true;
            group = "harmonia";
          };
          users.groups.harmonia = { };
          services.harmonia.cache = {
            enable = true;
            signKeyPaths = [ config.sops.secrets."harmonia-signing-key".path ];
            settings.bind = "[::]:5000";
          };
          networking.firewall.allowedTCPPorts = [ 5000 ];
        })

        (lib.mkIf (!isServer) {
          nix.settings = {
            extra-substituters = [
              "http://${lanAddress}:5000?priority=39"
              "http://${server}:5000?priority=40"
            ];
            # Fail over to the next cache quickly when homerpilab is unreachable
            connect-timeout = lib.mkDefault 5;
          };
        })

        {
          nix.settings.extra-trusted-public-keys = [
            "homeserver-cache:GnyJnLGzLHN2pdm9D6kzkSd3s3IHMb6SNDh0y9Akoz4="
          ];
        }
      ];
    };
}
