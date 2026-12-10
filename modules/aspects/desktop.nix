# GNOME workstation.
{
  # Every user on a desktop host (den's `user` class: users.users.<name>).
  # input: raw /dev/input access (every keyboard), so desktops only
  den.aspects.desktop.provides.to-users.user.extraGroups = [
    "audio"
    "video"
    "input"
  ];

  den.aspects.desktop.nixos = {
    services.xserver.enable = true;
    services.displayManager.gdm.enable = true;
    services.desktopManager.gnome.enable = true;

    services.xserver.xkb = {
      layout = "gb";
      variant = "colemak";
    };
    console.keyMap = "uk";

    services.printing.enable = true;

    services.pulseaudio.enable = false;
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      # module-x11-bell segfaults pipewire when Xwayland goes away (every
      # greeter hand-off and logout); the bell sound isn't worth it.
      extraConfig.pipewire."99-no-x11-bell"."context.properties"."module.x11.bell" = false;
    };
  };
}
