{ lan, ... }:
{
  den.aspects.homeserver.nixos =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      # Apps behind nginx: local port, the port of their Tailscale vhost, and
      # extra directives for the proxied location.
      proxiedApps = {
        hass = {
          port = 8123;
          tailscalePort = 8443;
        };
        paperless = {
          port = 28981;
          tailscalePort = 8444;
          extraConfig = ''
            proxy_read_timeout 300;
            proxy_connect_timeout 300;
            proxy_send_timeout 300;
            client_max_body_size 100M;
          '';
        };
        forgejo = {
          port = 3000;
          tailscalePort = 8447;
          extraConfig = ''
            client_max_body_size 512M;
          '';
        };
      };

      proxyVhost =
        app:
        {
          port,
          certificate,
          key,
        }:
        {
          onlySSL = true;
          sslCertificate = certificate;
          sslCertificateKey = key;
          listen = [
            {
              addr = "0.0.0.0";
              inherit port;
              ssl = true;
            }
          ];
          locations."/" = {
            proxyPass = "http://127.0.0.1:${toString app.port}";
            proxyWebsockets = true;
            extraConfig = app.extraConfig or "";
          };
        };
      bluetti-bt = pkgs.callPackage ./_bluetti-bt.nix { };
      solarman = pkgs.callPackage ./_solarman.nix { };
    in
    {
      imports = [
        ./_hardware-configuration.nix
        ./_backup.nix
      ];

      # Secrets read below. Their values (and owner, mode) come from
      # nix-config-private, which sets this host's sops file.
      sops.secrets = {
        homeserver-lan-cert = { };
        homeserver-lan-key = { };
        paperless-admin-pass = { };
        paperless-gmail-oauth-secret = { };
        restic-password = { };
        restic-repository = { };
      };

      # An hour after homerpilab's, so the two Pis never switch at once.
      services.nix-config-auto-rebuild = {
        enable = true;
        startAt = "*-*-* 03:30:00";
        skipWhileActive = [ "restic-backups-*.service" ];
      };

      # LAN gets only the HTTPS vhosts (SSH, Samba and Tailscale are opened by
      # their modules). The Tailscale HTTPS vhosts (84xx) open on tailscale0 only,
      # from base.nix.
      networking.firewall.allowedTCPPorts = [
        80 # HTTP (redirect to HTTPS)
        443 # HTTPS (LAN subdomains)
      ];

      services.tailscale = {
        extraSetFlags = [ "--accept-dns=true" ];
      };

      # `serve set-config --all` refuses to change an endpoint's type in place
      # ("want to serve tls-terminated-tcp, but port 443 is already serving
      # http"), so start from an empty serve config. This unit owns all of it.
      systemd.services.tailscale-serve.serviceConfig.ExecStartPre =
        "${lib.getExe config.services.tailscale.package} serve reset";

      services.nginx = {
        enable = true;
        recommendedTlsSettings = true;
        recommendedProxySettings = true;
        recommendedGzipSettings = true;

        virtualHosts = {
          "_redirect" = {
            serverName = "_";
            listen = [
              {
                addr = "0.0.0.0";
                port = 80;
              }
            ];
            extraConfig = ''
              return 301 https://$host$request_uri;
            '';
          };
        }
        # Each app gets <name>.homeserver.local on 443 (local CA certificate) and
        # <name>-tailscale on its own port (Tailscale certificate).
        // lib.concatMapAttrs (name: app: {
          "${name}.homeserver.local" = proxyVhost app {
            port = 443;
            certificate = config.sops.secrets."homeserver-lan-cert".path;
            key = config.sops.secrets."homeserver-lan-key".path;
          };
          "${name}-tailscale" = proxyVhost app {
            port = app.tailscalePort;
            certificate = "/var/lib/tailscale-certs/homeserver.crt";
            key = "/var/lib/tailscale-certs/homeserver.key";
          };
        }) proxiedApps;
      };

      # Bluetooth (required for Bluetti BLE integration)
      # The nixos-hardware overlay targets the vendor DT (uart0_pins); mainline
      # bcm2711-rpi-4-b.dtb already has the bluetooth node on uart0
      hardware.raspberry-pi."4".bluetooth.enable = false;
      hardware.bluetooth.enable = true;
      hardware.bluetooth.powerOnBoot = true;

      # Free ttyAMA0 from serial console so Bluetooth can use it
      # (sd-image-aarch64.nix sets console=ttyAMA0 by default). mkForce drops
      # every other module's parameters too, so the ones NixOS itself adds
      # (root=, lsm=, loglevel=) are repeated here.
      boot.kernelParams = lib.mkForce [
        "console=ttyS0,115200n8"
        "console=tty0"
        "root=fstab"
        "loglevel=${toString config.boot.consoleLogLevel}"
        "lsm=${lib.concatStringsSep "," config.security.lsm}"
        "nohibernate"
      ];

      services.home-assistant = {
        enable = true;
        extraComponents = [
          "default_config"
          "met"
          "esphome"
          "zha"
          "wiz"
          "bluetooth"
          "mobile_app"
        ];
        customComponents = [
          bluetti-bt
          solarman
        ];
        config = {
          default_config = { };
          homeassistant = {
            name = "Home";
            unit_system = "metric";
            time_zone = config.time.timeZone;
          };
          # http (bind 127.0.0.1:8123, trust the local nginx proxy) was migrated
          # by HA into /var/lib/hass/.storage/http and is managed in the UI under
          # Settings > System > Network; a yaml http: block is now ignored.
          mobile_app = { };
        };
      };

      # ConBee 2 Zigbee stick — grant HA service access to /dev/ttyACM*
      users.users.hass.extraGroups = [ "dialout" ];

      # The LAN vhosts have no DNS records and mdns4_minimal skips multi-label
      # names, so resolve them locally for services on this host.
      networking.hosts.${lan.homeserver} = lib.filter (lib.hasSuffix ".homeserver.local") (
        lib.attrNames config.services.nginx.virtualHosts
      );

      services.forgejo = {
        enable = true;
        database.type = "sqlite3";
        lfs.enable = true;
        settings = {
          server = {
            DOMAIN = "forgejo.homeserver.local";
            ROOT_URL = "https://forgejo.homeserver.local/";
            HTTP_ADDR = "127.0.0.1";
            HTTP_PORT = 3000;
          };
          service.DISABLE_REGISTRATION = true;
          session.COOKIE_SECURE = true;
          actions.ENABLED = true;
        };
      };

      # Samba shares and their users come from private-nix-config.homeserver;
      # server, wsdd and mDNS from the samba module.

      # Allowed hosts, CSRF origins and the Gmail OAuth client come from
      # private-nix-config.homeserver.
      services.paperless = {
        enable = true;
        # nginx proxies to it; nothing else needs to reach it
        address = "127.0.0.1";
        database.createLocally = true;
        passwordFile = config.sops.secrets."paperless-admin-pass".path;
        exporter = {
          enable = true;
          onCalendar = "*-*-* 23:00:00";
        };
        settings = {
          PAPERLESS_ADMIN_USER = "admin";
          PAPERLESS_URL = "https://paperless.homeserver.local";
          PAPERLESS_PROXY_SSL_HEADER = [
            "HTTP_X_FORWARDED_PROTO"
            "https"
          ];
          PAPERLESS_EMAIL_TASK_CRON = "*/10 * * * *";
        };
        environmentFile = config.sops.secrets."paperless-gmail-oauth-secret".path;
      };

      # restic backups (and homeserver-restore) to the append-only rest-server
      # on homerpilab, over Tailscale; see backup.nix
      homeserver.backup = {
        repositoryFile = config.sops.secrets."restic-repository".path;
        passwordFile = config.sops.secrets."restic-password".path;
      };

      # Tailscale HTTPS certificate provisioning. nginx must not wait on this: it
      # needs the network up, and during a switch NetworkManager only starts after
      # nginx's restart finishes, so an nginx -> tailscale-cert dependency deadlocks
      # the switch with the network down. nginx starts on whatever cert exists and
      # is reloaded once a fresh one lands.
      systemd.services.tailscale-cert = {
        description = "Provision Tailscale HTTPS certificates";
        after = [ "tailscaled.service" ];
        wants = [ "tailscaled.service" ];
        wantedBy = [ "multi-user.target" ];
        restartIfChanged = false;
        path = [
          config.services.tailscale.package
          pkgs.jq
        ];
        script = ''
          until tailscale status --json | jq -e '.Self.Online' > /dev/null 2>&1; do
            sleep 2
          done

          mkdir -p /var/lib/tailscale-certs

          TAILSCALE_HOSTNAME=$(tailscale status --json | jq -r '.Self.DNSName | rtrimstr(".")')

          tailscale cert \
            --cert-file /var/lib/tailscale-certs/homeserver.crt \
            --key-file /var/lib/tailscale-certs/homeserver.key \
            "$TAILSCALE_HOSTNAME"

          chmod 644 /var/lib/tailscale-certs/homeserver.crt
          chmod 600 /var/lib/tailscale-certs/homeserver.key
          chown nginx:nginx /var/lib/tailscale-certs/*

          # --no-block: never wait on nginx from here
          systemctl --no-block reload-or-restart nginx.service
        '';
        serviceConfig = {
          Type = "oneshot";
          # Not RemainAfterExit: the weekly timer can't re-run an active unit
          TimeoutStartSec = "15min";
        };
      };

      # Self-signed placeholder so nginx's config test passes before the first
      # Tailscale cert is fetched (fresh install, or tailnet not logged in yet)
      systemd.services.tailscale-cert-placeholder = {
        description = "Placeholder Tailscale HTTPS certificate for nginx";
        before = [ "nginx.service" ];
        requiredBy = [ "nginx.service" ];
        path = [ pkgs.openssl ];
        script = ''
          dir=/var/lib/tailscale-certs
          [ -s $dir/homeserver.crt ] && [ -s $dir/homeserver.key ] && exit 0
          mkdir -p $dir
          openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=placeholder \
            -keyout $dir/homeserver.key -out $dir/homeserver.crt
          chmod 644 $dir/homeserver.crt
          chmod 600 $dir/homeserver.key
          chown nginx:nginx $dir/*
        '';
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
      };

      # Timer to renew certs weekly (Tailscale certs expire after 90 days)
      systemd.timers.tailscale-cert = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "weekly";
          Persistent = true;
        };
      };

      system.stateVersion = "26.05";
    };
}
