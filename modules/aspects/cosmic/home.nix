# COSMIC session config through cosmic-manager; the desktop itself comes from
# the NixOS module (cosmic/nixos.nix).
#
# cosmic-manager writes each entry into ~/.config/cosmic with cosmic-ctl at
# activation. Entries set here win on every switch; anything left unset stays
# whatever COSMIC Settings last wrote.
#
# Look and keys follow the Hyprland session (which follows GNOME): gb+colemak
# and plain gb, click to focus, tiling with no gaps and a 1px accent hint,
# Adwaita dark with the slate accent, the same wallpaper, one top panel with
# the clock in the middle and no dock. Only bindings that differ from COSMIC's
# defaults (cosmic-comp's share/cosmic/.../Shortcuts/v1/defaults) are listed.
{ inputs, ... }:
{
  flake-file.inputs.cosmic-manager = {
    url = "github:HeitorAugustoLN/cosmic-manager";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.home-manager.follows = "home-manager";
    inputs.flake-parts.follows = "flake-parts";
  };

  den.aspects.cosmic.provides.to-users.homeManager =
    { config, ... }:
    let
      inherit (config.lib.cosmic) mkRON;

      enum = mkRON "enum";
      some = mkRON "optional";
      action = variant: value: enum { inherit variant value; };
      system = name: action "System" [ (enum name) ];

      # GNOME's "slate" accent, 6f8396.
      slate = {
        red = 0.435294;
        green = 0.513725;
        blue = 0.588235;
      };
    in
    {
      imports = [ inputs.cosmic-manager.homeManagerModules.cosmic-manager ];

      wayland.desktopManager.cosmic = {
        enable = true;

        compositor = {
          xkb_config = {
            rules = "";
            model = "";
            layout = "gb,gb";
            variant = "colemak,";
            options = some "terminate:ctrl_alt_bksp,lv3:ralt_switch";
            repeat_delay = 600;
            repeat_rate = 25;
          };

          input_touchpad = {
            state = enum "Enabled";
            click_method = some (enum "Clickfinger");
            disable_while_typing = some true;
            scroll_config = some {
              method = some (enum "TwoFinger");
              natural_scroll = some true;
              scroll_button = some null;
              scroll_factor = some null;
            };
            tap_config = some {
              enabled = true;
              button_map = some (enum "LeftRightMiddle");
              drag = true;
              drag_lock = false;
            };
          };

          # GNOME switches workspaces sideways (Super+Page_Up/Down, three-finger
          # horizontal swipe).
          workspaces = {
            workspace_layout = enum "Horizontal";
            workspace_mode = enum "OutputBound";
          };

          autotile = true;
          autotile_behavior = enum "Global";
          focus_follows_cursor = false;
          active_hint = true;
        };

        appearance.theme = {
          mode = "dark";
          dark = {
            accent = some slate;
            gaps = mkRON "tuple" [
              0
              0
            ];
            active_hint = 1;
          };
        };

        wallpapers = [
          {
            output = "all";
            source = action "Path" [ "${config.home.homeDirectory}/.config/background" ];
            filter_by_theme = false;
            filter_method = enum "Lanczos";
            scaling_mode = enum "Zoom";
            sampling_method = enum "Alphanumeric";
            rotation_frequency = 300;
          }
        ];

        applets.time.settings = {
          military_time = true;
          show_seconds = true;
          show_date_in_top_panel = true;
          show_weekday = true;
          # Monday
          first_day_of_week = 0;
        };

        systemActions = mkRON "map" [
          {
            key = enum "Terminal";
            value = "ghostty";
          }
        ];

        shortcuts = [
          {
            key = "Super+Return";
            description = some "Emacs";
            action = action "Spawn" [ "emacsclient -r -a ''" ];
          }
          {
            key = "Ctrl+Alt+T";
            action = system "Terminal";
          }
          {
            key = "Super+C";
            action = system "LockScreen";
          }
          {
            key = "Super+Shift+E";
            action = system "LogOut";
          }
          {
            key = "Super+Up";
            action = enum "Maximize";
          }
          {
            key = "Super+F";
            action = enum "Fullscreen";
          }
          {
            key = "Super+V";
            action = enum "ToggleWindowFloating";
          }
          {
            key = "Super+J";
            action = enum "ToggleOrientation";
          }
          # Super+arrows move the window, Super+Alt+arrows move focus.
          {
            key = "Super+Left";
            action = action "Move" [ (enum "Left") ];
          }
          {
            key = "Super+Right";
            action = action "Move" [ (enum "Right") ];
          }
          {
            key = "Super+Down";
            action = action "Move" [ (enum "Down") ];
          }
          {
            key = "Super+Page_Up";
            action = enum "PreviousWorkspace";
          }
          {
            key = "Super+Page_Down";
            action = enum "NextWorkspace";
          }
          {
            key = "Super+Shift+Page_Up";
            action = enum "MoveToPreviousWorkspace";
          }
          {
            key = "Super+Shift+Page_Down";
            action = enum "MoveToNextWorkspace";
          }
          {
            key = "Super+0";
            action = action "Workspace" [ 10 ];
          }
          {
            key = "Super+Shift+0";
            action = action "MoveToWorkspace" [ 10 ];
          }
        ]
        ++
          map
            (dir: {
              key = "Super+Alt+${dir}";
              action = action "Focus" [ (enum dir) ];
            })
            [
              "Left"
              "Right"
              "Up"
              "Down"
            ];

        # Only the top panel; COSMIC's default "Dock" is left out of the list.
        configFile."com.system76.CosmicPanel" = {
          version = 1;
          entries.entries = [ "Panel" ];
        };
      };
    };
}
