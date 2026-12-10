{ lan, ... }:
{
  den.aspects.thinkpad-x1-g3.piotr.homeManager =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      emacsclientFrameIfMissing = pkgs.writeShellScript "emacsclient-frame-if-missing" ''
        set -eu
        EMACSCLIENT="${config.programs.emacs.finalPackage}/bin/emacsclient"

        has_frame=$("$EMACSCLIENT" -e \
          '(if (seq-some (lambda (f) (and (frame-visible-p f) (display-graphic-p f))) (frame-list)) "yes" "no")' \
          2>/dev/null || echo '"no"')

        if [ "$has_frame" = '"yes"' ]; then
          exit 0
        fi

        exec "$EMACSCLIENT" -c -n
      '';

      # keyboxd -- spawned ad-hoc by gpg because ~/.gnupg/common.conf sets
      # `use-keyboxd`, and unlike gpg-agent it has no systemd unit of its own --
      # holds ~/.gnupg/public-keys.d/pubring.db.lock for its entire lifetime. When
      # the session is torn down at logout or suspend it gets killed without
      # releasing that lock, leaking one lock file per boot.
      #
      # A leaked lock is normally harmless: gpg reads the owning PID out of it and
      # breaks the lock once that process is gone. It turns fatal only when the PID
      # has since been reused by an unrelated long-lived process. gpg then sees a
      # live owner, waits, and every operation dies with
      # "keydb_search failed: Connection timed out". The Emacs daemon starts early
      # each boot and lands in the same low PID range keyboxd does, so the
      # collision is a question of when rather than if.
      #
      # Clear the locks at session start, but only when no keyboxd is actually
      # running, so a live lock is never yanked out from under one.
      gnupgStaleLockCleanup = pkgs.writeShellScript "gnupg-stale-lock-cleanup" ''
        set -eu
        GNUPGHOME="''${GNUPGHOME:-$HOME/.gnupg}"

        if ${pkgs.procps}/bin/pgrep -u "$(id -u)" -x keyboxd >/dev/null 2>&1; then
          echo "keyboxd is running; leaving its lock in place"
          exit 0
        fi

        rm -f "$GNUPGHOME/public-keys.d/pubring.db.lock"
        rm -f "$GNUPGHOME/public-keys.d/".#lk0x*
        rm -f "$GNUPGHOME/".#lk0x*
      '';
    in
    {
      home = {
        stateVersion = "26.05";
      };

      home.sessionVariables = {
        MOZ_DISABLE_RDD_SANDBOX = "1";
        # Stop magento-cloud from rewriting ~/.ssh/config (a home-manager symlink);
        # programs.ssh already includes ~/.magento-cloud/ssh/*.config.
        MAGENTO_CLOUD_CLI_API_WRITE_USER_SSH_CONFIG = "0";
      };

      # Sets XDG_{CACHE,CONFIG,DATA,STATE}_HOME. TODO: switch to the NixOS
      # xdg.directories module, which stable nixpkgs has since 26.11.
      xdg.enable = true;

      # Configure scdaemon to not hold exclusive access to YubiKey,
      # allowing FIDO2/WebAuthn to work alongside GPG smartcard
      programs.gpg.scdaemonSettings = {
        disable-ccid = true;
        card-timeout = 1;
      };

      programs.obs-studio = {
        enable = true;
        package = (
          pkgs.unstable-cuda.obs-studio.override {
            cudaSupport = true;
          }
        );
        plugins = with pkgs.unstable-cuda.obs-studio-plugins; [
          wlrobs
          obs-pipewire-audio-capture
        ];
      };

      dconf.settings = {
        "org/gnome/mutter" = {
          experimental-features = [
            "variable-refresh-rate"
          ];
        };

        "org/gnome/desktop/interface" = {
          enable-animations = false;
        };

        "org/gnome/software" = {
          download-updates = false;
          allow-updates = false;
        };

        "org/gnome/desktop/search-providers" = {
          disabled = [
            "org.gnome.Nautilus.desktop"
            "org.gnome.Calendar.desktop"
            "org.gnome.Contacts.desktop"
            "org.gnome.Characters.desktop"
            "org.gnome.clocks.desktop"
            "org.gnome.Software.desktop"
          ];
        };
      };

      # Only this host has the nixpkgs checkout; on the others the maintenance
      # timers failed every run with "cannot change to ...".
      programs.git.maintenance = {
        enable = true;
        repositories = [
          "${config.home.homeDirectory}/projects/opensource/nixos-nixpkgs"
        ];
      };

      programs.gh = {
        enable = true;
        package = pkgs.unstable.gh;
        settings = {
          git_protocol = "ssh";
        };
      };

      # Ordered ahead of gpg-agent so the first gpg operation of the session never
      # meets a leaked lock. See gnupgStaleLockCleanup above for the full story.
      # Default dependencies would order it after basic.target, which comes after
      # sockets.target and so after gpg-agent.socket: an ordering cycle that
      # systemd broke at every login by dropping the gpg-agent.socket or
      # sockets.target start job.
      systemd.user.services.gnupg-stale-lock-cleanup = {
        Unit = {
          Description = "Remove stale GnuPG keyboxd lock files";
          DefaultDependencies = false;
          Before = [
            "gpg-agent.socket"
            "gpg-agent.service"
          ];
        };
        Service = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${gnupgStaleLockCleanup}";
        };
        Install.WantedBy = [ "default.target" ];
      };

      # Open an Emacs frame on login, ordered after emacs.socket to avoid a race
      # where emacsclient fires before socket activation is ready and no frame
      # ever appears. The ExecStart guards against re-spawning a frame on rebuild:
      # home-manager restarts this unit whenever its content hash changes (which
      # happens whenever the emacs package store path moves), so a bare
      # `emacsclient -c -n` would create a duplicate frame on every rebuild.
      systemd.user.services.emacsclient-frame = {
        Unit = {
          Description = "Open an Emacs frame on login (idempotent)";
          After = [
            "emacs.socket"
            "graphical-session.target"
          ];
          Requires = [ "emacs.socket" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          Type = "forking";
          ExecStart = "${emacsclientFrameIfMissing}";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      home.packages = builtins.attrValues {
        inherit (pkgs)
          sox
          magento-cache-clean
          yq-go
          openvpn
          montserrat
          bc
          dig
          ;
        inherit (pkgs.unstable)
          audacity
          bun
          calibre
          ghostty
          gimp3
          nil
          slack
          yt-dlp
          devenv
          element-desktop
          bruno
          maven
          jdk11
          nixpkgs-review
          magento-cloud
          ispell
          libreoffice
          google-chrome
          open-in-mpv
          qpwgraph
          inkscape
          pipeline
          ripgrep
          forgejo-cli
          ;
        inherit (pkgs.unstable) pi-coding-agent;
        inherit (pkgs.unstable) davinci-resolve;
        inherit (pkgs.unstable.nerd-fonts) symbols-only;
        inherit (pkgs.unstable.jetbrains) idea;
        inherit (pkgs.unstable.nixVersions) latest;
        inherit (pkgs) claude-code;
        inherit (pkgs.unstable) mochi;
        inherit (pkgs) zeroclaw;
      };

      programs.bash = {
        # Source the sops-rendered Ollama env file in login shells (terminals,
        # SSH sessions).
        profileExtra = ''
          if [ -f "$HOME/.config/ollama/env" ]; then
            . "$HOME/.config/ollama/env"
            export OLLAMA_API_KEY
          fi
        '';

        shellAliases = {
          "ls" = "ls --color=auto";
          "la" = "ls -la";
          "ll" = "ls -l";
        };

        historyControl = [
          "erasedups"
          "ignoredups"
        ];
        historyIgnore = [ "exit" ];

        bashrcExtra = ''
          # BEGIN SNIPPET: Magento Cloud CLI configuration
          if [ -f "$HOME/"'.magento-cloud/shell-config.rc' ]; then . "$HOME/"'.magento-cloud/shell-config.rc'; fi
          # END SNIPPET
        '';
      };

      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;

        # home-manager always emits the "*" entry last, so first-match-wins still
        # resolves per-host blocks before these defaults.
        settings = {
          "*" = {
            ServerAliveInterval = 300;
            ForwardAgent = false;
            AddKeysToAgent = "no";
            Compression = false;
            ServerAliveCountMax = 3;
            HashKnownHosts = false;
            UserKnownHostsFile = "~/.ssh/known_hosts";
            ControlMaster = "no";
            ControlPath = "~/.ssh/master-%r@%n:%p";
            ControlPersist = "no";
          };

          "*.magento.cloud *.magentosite.cloud" = {
            Include = "~/.magento-cloud/ssh/*.config";
          };

          "homelab" = {
            HostName = lan.homelab;
            User = "piotr";
            IdentityFile = "~/.ssh/homelab";
          };
        };
      };
    };
}
