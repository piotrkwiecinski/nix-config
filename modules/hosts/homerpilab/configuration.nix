{
  den.aspects.homerpilab.nixos =
    {
      config,
      lib,
      ...
    }:
    {
      imports = [
        ./_hardware-configuration.nix
      ];

      # Secrets read below. Their values (and owner, mode) come from
      # nix-config-private, which sets this host's sops file.
      sops.secrets = {
        restic-htpasswd = { };
        restic-password = { };
      };

      # Serves the binary cache the other hosts substitute from
      homeCache.server.enable = true;

      # An hour before homeserver's, so the two Pis never switch at once; keeps
      # clear of the Sunday 04:00 restic prune/check.
      services.nix-config-auto-rebuild = {
        enable = true;
        startAt = "*-*-* 02:30:00";
        skipWhileActive = [ "restic-backups-*.service" ];
      };

      # Backup target for homeserver's restic jobs. Append-only, so a compromised
      # client can add snapshots but never delete or rewrite them. Open on the
      # tailnet only; homeserver reaches it there.
      services.restic.server = {
        enable = true;
        appendOnly = true;
        # Each htpasswd user only sees /<user>/
        privateRepos = true;
        htpasswd-file = config.sops.secrets."restic-htpasswd".path;
      };
      networking.firewall.interfaces.tailscale0.allowedTCPPorts = [
        (lib.toInt (lib.last (lib.splitString ":" config.services.restic.server.listenAddress)))
      ];

      # Retention runs here, against the repo on disk (rest-server can't delete
      # in append-only mode). No paths: the module then only does forget/prune
      # and check. Runs as `restic` so new files stay readable by rest-server.
      services.restic.backups.homeserver-prune = {
        user = "restic";
        repository = "${config.services.restic.server.dataDir}/homeserver";
        passwordFile = config.sops.secrets."restic-password".path;
        pruneOpts = [
          "--keep-daily 7"
          "--keep-weekly 4"
          "--keep-monthly 6"
        ];
        checkOpts = [ "--read-data-subset=5%" ];
        timerConfig = {
          OnCalendar = "Sun 04:00";
          Persistent = true;
        };
      };

      # Samba shares, their directories and users come from
      # private-nix-config.homerpilab-shares. Passwords are not declarative:
      # `sudo smbpasswd -a <user>`.

      system.stateVersion = "26.05";
    };
}
