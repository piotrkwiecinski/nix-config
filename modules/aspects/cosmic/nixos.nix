# COSMIC as an extra session next to GNOME and Hyprland: GDM lists it as
# "COSMIC". GDM stays the display manager (cosmic-greeter and GDM cannot both
# run). The user-side config lives in cosmic/home.nix.
{
  den.aspects.cosmic.nixos = {
    services.desktopManager.cosmic.enable = true;

    # cosmic-session stops only cosmic-session.target at logout. With linger the
    # user manager outlives the session, and xdg-desktop-portal (Requisite= on
    # graphical-session.target) keeps the target "needed", so it stays active;
    # the next GNOME (gnome-session) or Hyprland (uwsm) login then aborts with
    # "A graphical session is already running". GNOME and uwsm stop the target
    # themselves; this makes COSMIC's logout do the same. A drop-in on the
    # packaged unit.
    systemd.user.targets.cosmic-session.unitConfig.PropagatesStopTo = [
      "graphical-session.target"
    ];
  };
}
