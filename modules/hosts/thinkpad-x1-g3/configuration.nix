{ lan, ... }:
{
  den.aspects.thinkpad-x1-g3.nixos =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      homeserverDns = rec {
        dir = "/run/dnsmasq-homeserver";
        file = "${dir}/homeserver.conf";
        lanIp = lan.homeserver;
        tailscaleIp = "100.114.136.26";
      };
    in
    {
      # Secrets read below. Their values (and owner, mode) come from
      # nix-config-private, which sets this host's sops file.
      sops.secrets = {
        traefik-cert = { };
        traefik-key = { };
      };
      sops.templates.ollama-env = { };

      services.udev.packages = [
        pkgs.yubikey-personalization
        pkgs.libfido2
      ];
      # Referenced by the u2f udev rules (70-u2f.rules); without the group udevd
      # logs "Unknown group" on every event.
      users.groups.plugdev = { };
      users.users.piotr.extraGroups = [
        "plugdev"
        "ydotool"
      ];
      # piotr's user services run without an active login session
      users.users.piotr.linger = true;

      services.pcscd.enable = true;

      security.pam.yubico = {
        enable = true;
        mode = "challenge-response";
        # No `id`: challenge-response matches ~/.yubico/challenge-<serial> files
      };

      boot.kernelPackages = pkgs.linuxPackages_7_3;
      boot.binfmt.emulatedSystems = [ "aarch64-linux" ];
      # Static qemu: no exec chain, so it works in the nix sandbox with fixBinary (the default)
      boot.binfmt.preferStaticEmulators = true;

      boot.kernelParams = [
        "nvidia_drm.modeset=1"
        "nvidia_drm.fbdev=1"
        "i915.enable_psr=0" # Prevents flickering on ThinkPad X1
        "i915.enable_fbc=1" # Framebuffer compression for power saving
        "quiet"
        "loglevel=3"
        "systemd.show_status=auto"
        "rd.udev.log_level=3"
      ];

      # NVIDIA modules load during normal boot (not initrd) -- Intel iGPU
      # drives the display in PRIME offload mode, so early KMS is unnecessary.
      boot.kernelModules = [
        "iwlwifi"
        "nvidia"
        "nvidia_modeset"
        "nvidia_uvm"
        "nvidia_drm"
      ];

      boot.consoleLogLevel = 0;

      boot.loader.systemd-boot.enable = true;
      boot.loader.systemd-boot.configurationLimit = 3;
      boot.loader.efi.canTouchEfiVariables = true;
      boot.loader.timeout = 0;

      zramSwap = {
        enable = true;
        algorithm = "zstd";
        memoryPercent = 50;
      };

      # zram lives in RAM, so a full zram swap means the kernel OOM killer never
      # fires — the box just thrashes until it's unusable.
      # Let systemd-oomd kill the worst offender on sustained memory pressure in
      # system/user slices, or on swap usage above SwapUsedLimit.
      systemd.oomd = {
        enableSystemSlice = true;
        enableUserSlices = true;
      };
      systemd.slices."-".sliceConfig.ManagedOOMSwap = "kill";

      boot.kernel.sysctl = {
        "vm.swappiness" = 180;
        "vm.watermark_boost_factor" = 0;
        "vm.watermark_scale_factor" = 125;
        "vm.page-cluster" = 0;
        "vm.vfs_cache_pressure" = 50;
        "vm.dirty_background_ratio" = 5;
        "vm.dirty_ratio" = 10;
      };

      services.irqbalance.enable = true;

      services.power-profiles-daemon.enable = false;

      services.tlp = {
        enable = true;
        settings = {
          CPU_SCALING_GOVERNOR_ON_AC = "performance";
          CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
          CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
          CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
          CPU_MIN_PERF_ON_AC = 0;
          CPU_MAX_PERF_ON_AC = 100;
          CPU_MIN_PERF_ON_BAT = 0;
          CPU_MAX_PERF_ON_BAT = 30;
          CPU_BOOST_ON_AC = 1;
          CPU_BOOST_ON_BAT = 0;
          WIFI_PWR_ON_AC = "off";
          WIFI_PWR_ON_BAT = "on";
          PCIE_ASPM_ON_AC = "default";
          PCIE_ASPM_ON_BAT = "powersupersave";
          RUNTIME_PM_ON_AC = "on";
          RUNTIME_PM_ON_BAT = "auto";
          START_CHARGE_THRESH_BAT0 = 20;
          STOP_CHARGE_THRESH_BAT0 = 80;
          SATA_LINKPWR_ON_AC = "med_power_with_dipm";
          SATA_LINKPWR_ON_BAT = "med_power_with_dipm";
          USB_AUTOSUSPEND = 1;
        };
      };

      services.thermald.enable = true;

      services.fwupd.enable = true;

      nix = {
        settings = {
          max-jobs = 4;
          cores = 4;
          max-substitution-jobs = 32;
          http-connections = 50;
          stalled-download-timeout = 15;
          download-attempts = 3;
          narinfo-cache-negative-ttl = 300;
          extra-substituters = [
            "https://emacs-ci.cachix.org?priority=42"
            "https://devenv.cachix.org?priority=43"
            "https://cache.nixos-cuda.org?priority=44"
          ];
          extra-trusted-public-keys = [
            "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
            "emacs-ci.cachix.org-1:B5FVOrxhXXrOL0S+tQ7USrhjMT5iOPH+QN9q0NItom4="
            "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
          ];
          flake-registry = "";
          keep-outputs = true;
          keep-derivations = true;
        };
        daemonCPUSchedPolicy = "batch";
        daemonIOSchedClass = "best-effort";
        daemonIOSchedPriority = 4;
      };

      systemd.services.NetworkManager-wait-online.enable = false;

      networking.networkmanager.plugins = with pkgs; [
        networkmanager-openvpn
      ];

      # `tailscale serve` (https://thinkpad-x1-g3.<tailnet>.ts.net) listens on
      # the tailnet address itself, behind the firewall. Rootless podman has no
      # host bridge: pasta delivers container-to-host traffic (e.g. Xdebug on
      # host.containers.internal:9003) as local connections, so no dev ports open.
      networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 443 ];

      # With resolved, tailscale registers MagicDNS as a split-DNS route for the
      # tailnet only. Subnet routes stay off so they cannot shadow OpenVPN or the
      # container networks.
      services.tailscale.extraSetFlags = [
        "--accept-dns=true"
        "--accept-routes=false"
      ];

      i18n.extraLocaleSettings = {
        LC_ADDRESS = "it_IT.UTF-8";
        LC_IDENTIFICATION = "it_IT.UTF-8";
        LC_MEASUREMENT = "it_IT.UTF-8";
        LC_MONETARY = "it_IT.UTF-8";
        LC_NAME = "it_IT.UTF-8";
        LC_NUMERIC = "it_IT.UTF-8";
        LC_PAPER = "it_IT.UTF-8";
        LC_TELEPHONE = "it_IT.UTF-8";
        LC_TIME = "it_IT.UTF-8";
      };

      services.xserver.videoDrivers = [ "nvidia" ];

      # Resolve *.local (homeserver.local, homerpilab.local) outside of gvfs too,
      # and publish thinkpad-x1-g3.local for the Pis' remote builder. Only on
      # Wi-Fi, so container and tailscale addresses are not advertised.
      services.avahi = {
        nssmdns4 = true;
        settings = {
          server.allow-interfaces = [ "wlp0s20f3" ];
          publish = {
            disable-publishing = false;
            publish-addresses = true;
          };
        };
      };
      environment.gnome.excludePackages = builtins.attrValues {
        inherit (pkgs)
          epiphany
          gnome-logs
          gnome-weather
          totem
          ;
      };

      services.gnome.localsearch.enable = false;
      services.gnome.tinysparql.enable = false;
      services.gnome.gnome-browser-connector.enable = false;
      services.gnome.gnome-initial-setup.enable = false;
      services.gnome.gnome-remote-desktop.enable = false;
      services.gnome.rygel.enable = false;
      services.gnome.gnome-user-share.enable = false;

      services.printing.browsed.enable = false;

      # resolved has no wildcard records, so these zones go to dnsmasq
      services.resolved.dnsDelegates.dev.Delegate = {
        DNS = "127.0.0.1:5300";
        # "~" makes them routing-only, not search domains
        Domains = [
          "~test"
          "~loc"
          "~homeserver.local"
          "~homerpilab.local"
        ];
      };

      # Wildcard dev domains (*.test → traefik) and *.homeserver.local and
      # *.homerpilab.local vhosts, which mdns4_minimal skips; only reached through
      # the delegate above. homerpilab stays LAN-only; homeserver's address is
      # picked per network, see homeserverDns below.
      services.dnsmasq = {
        enable = true;
        alwaysKeepRunning = true;
        resolveLocalQueries = false;
        settings = {
          listen-address = "127.0.0.1";
          port = 5300;
          bind-interfaces = true;
          no-resolv = true;
          address = [
            "/test/127.0.0.1"
            "/loc/127.0.0.1"
            "/homerpilab.local/${lan.homerpilab}"
          ];
          conf-dir = homeserverDns.dir;
        };
      };

      # *.homeserver.local resolves to the LAN address at home and to the Tailscale
      # address elsewhere, so the same names (Forgejo web and SSH, hass,
      # paperless, ...) work everywhere. On every NetworkManager event the
      # dispatcher script probes https://forgejo.homeserver.local/ on the LAN
      # address with certificate checking: only the real homeserver holds a
      # certificate from the local CA, so another 192.168.68.x network does not
      # pass. The tmpfiles default (Tailscale) covers boot before the first event.
      # The Tailscale address changes if homeserver is removed from the tailnet
      # and re-registered.
      systemd.tmpfiles.settings.homeserver-dns = {
        ${homeserverDns.dir}.d.mode = "0755";
        ${homeserverDns.file}.f = {
          mode = "0644";
          argument = "address=/homeserver.local/${homeserverDns.tailscaleIp}";
        };
      };

      networking.networkmanager.dispatcherScripts = [
        {
          type = "basic";
          source = pkgs.writeShellScript "homeserver-dns" ''
            set -u
            PATH=${
              lib.makeBinPath [
                pkgs.coreutils
                pkgs.curl
                pkgs.systemd
                pkgs.util-linux
              ]
            }
            case "''${2:-}" in
              up | down | dhcp4-change | connectivity-change) ;;
              *) exit 0 ;;
            esac

            exec 9>/run/homeserver-dns.lock
            flock 9

            ip=${homeserverDns.tailscaleIp}
            for _ in 1 2 3; do
              if curl -s -o /dev/null --max-time 1 \
                --resolve forgejo.homeserver.local:443:${homeserverDns.lanIp} \
                https://forgejo.homeserver.local/; then
                ip=${homeserverDns.lanIp}
                break
              fi
              sleep 1
            done

            line="address=/homeserver.local/$ip"
            [ "$(cat ${homeserverDns.file} 2>/dev/null)" = "$line" ] && exit 0
            echo "$line" > ${homeserverDns.file}.tmp
            mv ${homeserverDns.file}.tmp ${homeserverDns.file}
            systemctl try-restart dnsmasq.service
            resolvectl flush-caches
            echo "homeserver.local -> $ip"
          '';
        }
      ];

      # Ad/tracker blocking via /etc/hosts, which resolved answers from
      networking.stevenblack.enable = true;

      hardware.nvidia = {
        open = false;
        nvidiaPersistenced = false; # Disabled: allows GPU D3 sleep with finegrained PM

        powerManagement = {
          enable = true;
          finegrained = true;
        };

        prime = {
          intelBusId = "PCI:0:2:0";
          nvidiaBusId = "PCI:1:0:0";
          offload = {
            enable = true;
            enableOffloadCmd = true;
          };
        };
      };
      services.pipewire = {
        extraConfig.pipewire."92-low-latency" = {
          "context.properties" = {
            "default.clock.rate" = 48000;
            "default.clock.quantum" = 256;
            "default.clock.min-quantum" = 64;
            "default.clock.max-quantum" = 1024;
          };
        };

        extraConfig.pipewire-pulse."92-low-latency" = {
          "pulse.properties" = {
            "pulse.min.req" = "64/48000";
            "pulse.default.req" = "256/48000";
            "pulse.max.req" = "1024/48000";
            "pulse.min.quantum" = "64/48000";
            "pulse.max.quantum" = "1024/48000";
          };
        };

        wireplumber.extraConfig."99-disable-suspend" = {
          "monitor.alsa.rules" = [
            {
              # Entries in matches are alternatives: outputs or inputs
              matches = [
                { "node.name" = "~alsa_output.*"; }
                { "node.name" = "~alsa_input.*"; }
              ];
              actions.update-props."session.suspend-timeout-seconds" = 0;
            }
          ];
        };
      };

      # The GDM greeter (dynamic users gdm-greeter, gdm-greeter-N, all in group
      # gdm) runs its own PipeWire/WirePlumber. At autologin it probes sof-hda-dsp
      # at the same moment as the user session, holds the speaker PCM, and the
      # user's WirePlumber gets EBUSY, marks the HiFi profiles unsupported and
      # leaves the card on "off" (Dummy Output only). The greeter needs no audio.
      systemd.user.sockets.pipewire.unitConfig.ConditionGroup = "!gdm";
      systemd.user.sockets.pipewire-pulse.unitConfig.ConditionGroup = "!gdm";
      systemd.user.services.pipewire.unitConfig.ConditionGroup = "!gdm";
      systemd.user.services.pipewire-pulse.unitConfig.ConditionGroup = "!gdm";
      systemd.user.services.wireplumber.unitConfig.ConditionGroup = "!gdm";

      programs.appimage = {
        enable = true;
        binfmt = true;
      };

      hardware.graphics = {
        enable = true;

        extraPackages = with pkgs; [
          intel-media-driver
          intel-vaapi-driver
          nvidia-vaapi-driver
          vulkan-validation-layers
        ];
      };

      environment.sessionVariables = {
        NVD_BACKEND = "direct";
      };

      environment.systemPackages = builtins.attrValues {
        # keepassxc is installed by home-manager; listed here too so polkit
        # sees its quick-unlock action (share/polkit-1/actions).
        inherit (pkgs)
          beyond-identity
          docker-compose
          gnome-tweaks
          keepassxc
          tmux
          ;
        inherit (pkgs.unstable)
          libnotify
          yubioath-flutter
          ;
      };

      # Rootless podman: containers run as piotr from the socket-activated user
      # service, no daemon and no root-equivalent group. `docker` is the podman
      # shim, and `docker compose` hands off to docker-compose, which talks to the
      # user socket. Published ports are ordinary pasta sockets on the host, so
      # the NixOS firewall covers them.
      virtualisation.podman = {
        enable = true;
        dockerCompat = true;
        defaultNetwork.settings.dns_enabled = true;
      };
      environment.sessionVariables.DOCKER_HOST = "unix:///run/user/1000/podman/podman.sock";

      # PRIME offload env vars are required because the Ollama systemd service
      # doesn't automatically use the dGPU (unlike user-session apps).
      # OLLAMA_API_KEY is injected via a sops-rendered EnvironmentFile so the
      # secret never appears as plaintext in the Nix store.
      services.ollama = {
        enable = true;
        package = pkgs.unstable-cuda.ollama-cuda;
        loadModels = [
          "qwen3:4b" # 2.5 GB — fits in 4 GB VRAM; base model for qwen3:4b-32k custom variant
          "translategemma:4b" # 3.3 GB — fits in 4 GB VRAM; translation (EN/IT/PL/JA)
          "deepseek-r1:7b" # 4.7 GB — CPU+RAM; reasoning and research tasks
        ];
        environmentVariables = {
          __NV_PRIME_RENDER_OFFLOAD = "1";
          __GLX_VENDOR_LIBRARY_NAME = "nvidia";
          CUDA_VISIBLE_DEVICES = "0";
          OLLAMA_CONTEXT_LENGTH = "32768";
          LLAMA_ARG_FIT_TARGET = "256";
          # Keep models resident for an hour (default 5m) so they don't reload between tasks.
          OLLAMA_KEEP_ALIVE = "1h";
        };
      };

      systemd.services.ollama.serviceConfig = {
        EnvironmentFile = config.sops.templates."ollama-env".path;
        MemoryHigh = "10G";
        MemoryMax = "12G";
        MemorySwapMax = "2G";
      };

      services.traefik = {
        enable = true;

        staticConfigFile = (pkgs.formats.toml { }).generate "traefik-static.toml" {
          api = {
            insecure = true;
            dashboard = true;
          };
          # Loopback only: *.test/*.loc resolve to 127.0.0.1, and a wildcard bind
          # collides with `tailscale serve` holding 443 on the tailnet address
          entryPoints = {
            # api.insecure serves the dashboard on this entrypoint, which
            # otherwise defaults to :8080 on every interface
            traefik.address = "127.0.0.1:8080";
            web = {
              address = "127.0.0.1:80";
              reusePort = true;
            };
            websecure = {
              address = "127.0.0.1:443";
              reusePort = true;
            };
          };
          providers.file = {
            directory = "/home/piotr/.config/traefik/dynamic";
            watch = true;
          };
          log.level = "info";
          global = {
            checkNewVersion = false;
            sendAnonymousUsage = false;
          };
          serversTransport.insecureSkipVerify = true;
          accessLog.filePath = "/var/lib/traefik/access.log";
        };
      };

      systemd.services.traefik = {
        serviceConfig = {
          ProtectHome = lib.mkForce "tmpfs";
          BindReadOnlyPaths = [ "/home/piotr/.config/traefik/dynamic" ];
        };
      };

      programs.ydotool.enable = true;

      programs.gnupg.agent = {
        enable = true;
        enableSSHSupport = true;
        pinentryPackage = pkgs.pinentry-curses;
        enableExtraSocket = true;
      };

      # Remote builds from the Pis, as user nix-ssh. sshd forces the command to
      # `nix-daemon --stdio` (ssh-ng) with no TTY or forwarding, so the key never
      # gets a shell. Trusted, so the Pis can copy unsigned build inputs here.
      nix.sshServe = {
        enable = true;
        protocol = "ssh-ng";
        write = true;
        trusted = true;
        keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMB6N/SY2fb+OqMYrB1P24ac44V1D/qMHTQ+4oZizPiw piotr@thinkpad-x1-g3"
        ];
      };

      security.sudo.extraRules = [
        {
          users = [ "piotr" ];
          commands = [
            {
              command = "/run/current-system/sw/bin/nixos-rebuild";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];

      systemd.tmpfiles.rules =
        let
          traefikTlsConfig = pkgs.writeText "traefik-tls.toml" ''
            [[tls.certificates]]
            certFile = "${config.sops.secrets."traefik-cert".path}"
            keyFile = "${config.sops.secrets."traefik-key".path}"

            [tls.stores.default.defaultCertificate]
            certFile = "${config.sops.secrets."traefik-cert".path}"
            keyFile = "${config.sops.secrets."traefik-key".path}"
          '';
        in
        [
          "d /home/piotr/.config/traefik 0755 piotr users -"
          "d /home/piotr/.config/traefik/dynamic 0755 piotr users -"
          "L+ /home/piotr/.config/traefik/dynamic/tls.toml - - - - ${traefikTlsConfig}"
        ];

      # Release of the first install; do not bump (see the option docs).
      system.stateVersion = "26.05";
    };
}
