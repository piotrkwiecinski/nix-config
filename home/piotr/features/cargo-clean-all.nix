# Daily timer that removes the `target/` directory of every cargo project
# under ~/projects that has not been compiled for a while, so builds of
# projects no longer being worked on do not pile up in the home directory.
#
# cargo-clean-all decides per project: a target directory that was compiled
# within `keepDays` is left alone whole, however much old output it holds.
{
  config,
  pkgs,
  ...
}:
let
  projectsDir = "${config.home.homeDirectory}/projects";
  keepDays = 14;
in
{
  systemd.user.services.cargo-clean-all = {
    Unit = {
      Description = "Remove cargo target directories not compiled for ${toString keepDays} days";
      # Hosts without a projects checkout have nothing to clean.
      ConditionPathIsDirectory = projectsDir;
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.unstable.cargo-clean-all}/bin/cargo-clean-all clean-all --yes --keep-days ${toString keepDays} ${projectsDir}";
      # Scanning and deleting tens of gigabytes must not slow down a build or
      # the desktop.
      Nice = 19;
      IOSchedulingClass = "idle";
      TimeoutStartSec = "1h";
    };
  };

  systemd.user.timers.cargo-clean-all = {
    Unit.Description = "Daily cleanup of stale cargo target directories";
    Timer = {
      OnCalendar = "*-*-* 12:00:00";
      # Run after the next boot when the machine was off at the scheduled time.
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
