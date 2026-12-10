{
  config,
  pkgs,
  inputs,
  lib,
  ...
}:
let
  flakeDir = "/home/piotr/projects/personal/nix-config";

  # Preflight shared by all auto-update services. Bails out (exit 0, so the
  # unit is not marked failed) when it is unsafe to run:
  #
  #   * another auto-update run is already in flight -- the two timers can
  #     otherwise overlap and deadlock each other on the nix store lock;
  #   * a nixos-rebuild is already running, whether ours or a manual one;
  #   * the working tree has uncommitted changes to tracked files. These would
  #     be activated by `nixos-rebuild switch` (flakes build from the working
  #     tree) and swept into the automation's own commit.
  autoUpdatePreflight = ''
    exec 9>"''${XDG_RUNTIME_DIR:-/tmp}/nix-config-auto-update.lock"
    if ! ${pkgs.util-linux}/bin/flock -n 9; then
      echo "Another auto-update run is in progress; skipping."
      exit 0
    fi

    # Matches both `nixos-rebuild switch ...` and the nixos-rebuild-ng
    # `.nixos-rebuild-wrapped switch ...` form. Requiring a subcommand keeps
    # unrelated command lines that merely mention the string from blocking us.
    if ${pkgs.procps}/bin/pgrep -f \
      'nixos-rebuild[^ ]* +(switch|build|boot|test|dry-activate|dry-build)' \
      >/dev/null 2>&1; then
      echo "A nixos-rebuild is already running; skipping."
      exit 0
    fi

    # `<4>` is the syslog warning prefix systemd strips and honours, so these
    # skips surface under `journalctl -p warning` rather than looking like
    # ordinary successful runs. This bail-out is the one failure mode with no
    # outward symptom: the unit exits 0 either way, so a tree left dirty by an
    # interrupted run silently parks the automation indefinitely.
    if ! git diff --quiet HEAD --; then
      echo "<4>Working tree has uncommitted changes; skipping to avoid"
      echo "<4>activating or committing manual edits."
      echo "<4>Nothing will auto-update until ${flakeDir} is clean."
      exit 0
    fi
  '';

  # Shared body for all auto-update services.
  #
  # `nixos-rebuild switch` activates home-manager, which restarts every user
  # unit whose definition changed -- and since flake.lock has just moved, that
  # includes the very unit running this script. systemd tears the old cgroup
  # down with SIGTERM, so nothing sequenced after the switch ever runs. Killed
  # before `git commit`, the run would leave flake.lock dirty and the dirty-tree
  # preflight would then skip every later firing, each exiting 0. Hence:
  #
  #   * commit and push as soon as the build proves the new lock
  #     good, before switching. The build is the real gate; committing ahead of
  #     activation means being killed during it costs nothing, because the tree
  #     is already clean for the next run.
  #   * trap INT and TERM alongside ERR: a SIGTERM is not an ERR, so otherwise a
  #     killed run orphans flake.lock.bak and leaves the lock dirty.
  #
  # Evaluation and build run as this user, so the commit and push use the
  # user's git identity and keys. Root only activates the finished store path;
  # sudoers already allows nixos-rebuild without a password.
  mkAutoUpdateScript =
    {
      name,
      # Either the inputs to update, or (skipInputs) every root input of
      # flake.lock but these, so a newly added input is never left out.
      inputsToUpdate ? null,
      skipInputs ? null,
      commitMessage,
      # Runs after the preflight, holding the lock; `exit 0` skips the run.
      precheck ? "",
    }:
    pkgs.writeShellScript name ''
      set -euo pipefail

      cd ${lib.escapeShellArg flakeDir}

      ${autoUpdatePreflight}

      ${precheck}

      restoreLock() {
        if [ -f flake.lock.bak ]; then
          mv -f flake.lock.bak flake.lock
        fi
      }
      trap restoreLock ERR INT TERM

      cp flake.lock flake.lock.bak

      ${
        if skipInputs != null then
          ''
            mapfile -t inputs < <(${lib.getExe pkgs.jq} -r \
              --argjson skip ${lib.escapeShellArg (builtins.toJSON skipInputs)} \
              '.nodes[.root].inputs | keys - $skip | .[]' flake.lock)
            # No names would update every input, the skipped ones included.
            [ "''${#inputs[@]}" -gt 0 ] || { echo "No inputs to update in flake.lock" >&2; exit 1; }
            nix flake update "''${inputs[@]}"
          ''
        else
          "nix flake update ${lib.escapeShellArgs inputsToUpdate}"
      }

      if git diff --quiet flake.lock; then
        rm -f flake.lock.bak
        echo "No flake.lock changes, nothing to do."
        exit 0
      fi

      if ! system=$(nix build --no-link --print-out-paths \
          ".#nixosConfigurations.thinkpad-x1-g3.config.system.build.toplevel"); then
        echo "Build failed, rolling back flake.lock"
        restoreLock
        exit 1
      fi

      # A commit that bypassed the lock above took our update with it. Restoring
      # the backup now would put an older lock in the tree and park later runs.
      if git diff --quiet HEAD -- flake.lock; then
        rm -f flake.lock.bak
        echo "<4>flake.lock was committed by something else during this run; not switching."
        exit 0
      fi

      git commit -m ${lib.escapeShellArg commitMessage} -- flake.lock
      git push
      rm -f flake.lock.bak
      # Past this point there is no backup to restore and the lock is safely
      # committed, so a SIGTERM from our own activation is harmless.
      trap - ERR INT TERM

      # --no-reexec: without --flake, nixos-rebuild-ng would rebuild itself from
      # <nixpkgs/nixos> before switching, which fails on a channel-less system.
      sudo nixos-rebuild switch --no-reexec --store-path "$system"
    '';

  updateClaudeCodeScript = mkAutoUpdateScript {
    name = "update-claude-code-flake";
    inputsToUpdate = [ "claude-code-overlay" ];
    commitMessage = "flake: auto-update claude-code-overlay";
  };

  # nixpkgs-unstable-cuda on its own, about once a month. services.ollama takes
  # ollama-cuda from it, and a bump can break the whole system build ("CUDA
  # Toolkit not found" in ggml-cuda), which is why update-flake-inputs leaves it
  # out. Here the build is the gate: a failed build restores flake.lock and
  # fails the unit, and the next firing tries again. The timer fires twice a
  # week and this check skips while the locked revision is under 30 days old,
  # so a run lost to the lock or a powered-off laptop costs days, not a month.
  updateCudaScript = mkAutoUpdateScript {
    name = "update-cuda-flake";
    inputsToUpdate = [ "nixpkgs-unstable-cuda" ];
    commitMessage = "flake: auto-update nixpkgs-unstable-cuda";
    precheck = ''
      locked=$(${pkgs.jq}/bin/jq -r '.nodes["nixpkgs-unstable-cuda"].locked.lastModified' flake.lock)
      age_days=$(( ($(date +%s) - locked) / 86400 ))
      if [ "$age_days" -lt 30 ]; then
        echo "nixpkgs-unstable-cuda is $age_days days old (< 30); skipping."
        exit 0
      fi
      echo "nixpkgs-unstable-cuda is $age_days days old; updating."
    '';
  };

  updateFlakeInputsScript = mkAutoUpdateScript {
    name = "update-flake-inputs";
    # These two have their own timers; see updateCudaScript.
    skipInputs = [
      "nixpkgs-unstable-cuda"
      "claude-code-overlay"
    ];
    commitMessage = "chore: auto-update";
  };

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
  imports = [
    inputs.private-nix-config.homeManagerModules.sops
    inputs.private-nix-config.homeManagerModules.sops-config
    inputs.private-nix-config.inputs.calstart.homeManagerModules.default
    inputs.private-nix-config.homeManagerModules.work
    inputs.private-nix-config.homeManagerModules.media
    inputs.private-nix-config.homeManagerModules.leechblock
    inputs.private-nix-config.homeManagerModules.thinkpad-x1-g3
    ./profiles/workstation.nix
    ./features/mpv.nix
    ./features/desktop/hyprland
    ./features/desktop/cosmic
  ];

  home = {
    stateVersion = "26.05";
  };

  home.sessionVariables = {
    MOZ_ENABLE_WAYLAND = "1";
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
        HostName = "192.168.68.100";
        User = "piotr";
        IdentityFile = "~/.ssh/homelab";
      };
    };
  };

  systemd.user.services.update-claude-code-flake = {
    Unit = {
      Description = "Auto-update claude-code-overlay flake input";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
      # The run activates the generation that redefines this unit; keep the
      # running instance instead of SIGTERMing it and starting a fresh run.
      X-SwitchMethod = "keep-old";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${updateClaudeCodeScript}";
      # Without this a hung rebuild lingers indefinitely, and the pgrep guard
      # would then make every later run skip.
      TimeoutStartSec = "1h";
      Environment = "PATH=${
        lib.makeBinPath [
          pkgs.nix
          pkgs.git
        ]
      }:/run/wrappers/bin:/run/current-system/sw/bin";
    };
  };

  systemd.user.timers.update-claude-code-flake = {
    Unit.Description = "Timer for claude-code-overlay update";
    Timer = {
      OnCalendar = [
        "*-*-* 08:00:00"
        "*-*-* 12:00:00"
        "*-*-* 16:00:00"
        "*-*-* 20:00:00"
      ];
      Persistent = false;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  systemd.user.services.update-flake-inputs = {
    Unit = {
      Description = "Auto-update flake inputs (excluding CUDA and overlays)";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
      # The run activates the generation that redefines this unit; keep the
      # running instance instead of SIGTERMing it and starting a fresh run.
      X-SwitchMethod = "keep-old";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${updateFlakeInputsScript}";
      # Without this a hung rebuild lingers indefinitely, and the pgrep guard
      # would then make every later run skip.
      TimeoutStartSec = "1h";
      Environment = "PATH=${
        lib.makeBinPath [
          pkgs.nix
          pkgs.git
        ]
      }:/run/wrappers/bin:/run/current-system/sw/bin";
    };
  };

  # Shares the auto-update lock and preflight, so it skips while another
  # update, a manual nixos-rebuild or a dirty tree is in the
  # way. Its slot (Mon/Thu 10:30) avoids the other timers' firings.
  systemd.user.services.update-cuda-flake = {
    Unit = {
      Description = "Auto-update nixpkgs-unstable-cuda when it is 30+ days old";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
      X-SwitchMethod = "keep-old";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${updateCudaScript}";
      # CUDA packages (ollama-cuda, obs-studio) may build from source.
      TimeoutStartSec = "3h";
      Environment = "PATH=${
        lib.makeBinPath [
          pkgs.nix
          pkgs.git
        ]
      }:/run/wrappers/bin:/run/current-system/sw/bin";
    };
  };

  systemd.user.timers.update-cuda-flake = {
    Unit.Description = "Timer for nixpkgs-unstable-cuda update";
    Timer = {
      OnCalendar = "Mon,Thu *-*-* 10:30:00";
      Persistent = false;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  systemd.user.timers.update-flake-inputs = {
    Unit.Description = "Timer for flake inputs update (excluding CUDA and overlays)";
    Timer = {
      OnCalendar = [
        "Fri,Sat,Sun *-*-* 09:00:00"
        "Fri,Sat,Sun *-*-* 17:00:00"
      ];
      Persistent = false;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
