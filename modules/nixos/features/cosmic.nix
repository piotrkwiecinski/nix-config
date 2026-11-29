# COSMIC as an extra session next to GNOME and Hyprland: GDM lists it as
# "COSMIC". GDM stays the display manager (cosmic-greeter and GDM cannot both
# run). The user-side config lives in home/piotr/features/desktop/cosmic.
{
  services.desktopManager.cosmic.enable = true;
}
