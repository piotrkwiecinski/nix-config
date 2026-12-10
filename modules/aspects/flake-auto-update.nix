# Timers that update flake inputs of this nix-config checkout, build the
# thinkpad, commit and push the new lock, then switch to it.
{
  den.aspects.flake-auto-update.homeManager =
    { pkgs, lib, ... }:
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

      # One user service and timer per entry.
      updates = {
        update-claude-code-flake = {
          script = updateClaudeCodeScript;
          description = "Auto-update claude-code-overlay flake input";
          timerDescription = "Timer for claude-code-overlay update";
          onCalendar = [
            "*-*-* 08:00:00"
            "*-*-* 12:00:00"
            "*-*-* 16:00:00"
            "*-*-* 20:00:00"
          ];
        };

        update-flake-inputs = {
          script = updateFlakeInputsScript;
          description = "Auto-update flake inputs (excluding CUDA and overlays)";
          timerDescription = "Timer for flake inputs update (excluding CUDA and overlays)";
          onCalendar = [
            "Fri,Sat,Sun *-*-* 09:00:00"
            "Fri,Sat,Sun *-*-* 17:00:00"
          ];
        };

        # Its slot (Mon/Thu 10:30) avoids the other timers' firings.
        update-cuda-flake = {
          script = updateCudaScript;
          description = "Auto-update nixpkgs-unstable-cuda when it is 30+ days old";
          timerDescription = "Timer for nixpkgs-unstable-cuda update";
          onCalendar = "Mon,Thu *-*-* 10:30:00";
          # CUDA packages (ollama-cuda, obs-studio) may build from source.
          timeout = "3h";
        };
      };
    in
    {
      systemd.user.services = lib.mapAttrs (_: u: {
        Unit = {
          Description = u.description;
          After = [ "network-online.target" ];
          Wants = [ "network-online.target" ];
          # The run activates the generation that redefines this unit; keep the
          # running instance instead of SIGTERMing it and starting a fresh run.
          X-SwitchMethod = "keep-old";
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${u.script}";
          # Without this a hung rebuild lingers indefinitely, and the pgrep guard
          # would then make every later run skip.
          TimeoutStartSec = u.timeout or "1h";
          Environment = "PATH=${
            lib.makeBinPath [
              pkgs.nix
              pkgs.git
            ]
          }:/run/wrappers/bin:/run/current-system/sw/bin";
        };
      }) updates;

      systemd.user.timers = lib.mapAttrs (_: u: {
        Unit.Description = u.timerDescription;
        Timer = {
          OnCalendar = u.onCalendar;
          Persistent = false;
        };
        Install.WantedBy = [ "timers.target" ];
      }) updates;
    };
}
