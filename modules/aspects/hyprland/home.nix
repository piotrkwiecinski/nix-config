# Hyprland session config; the compositor itself comes from the NixOS module
# (hyprland/nixos.nix).
#
# Helpers never hang off graphical-session.target, which GNOME reaches too
# (mako would fight gnome-shell for the notification bus name, hypridle would
# lock the screen a second time, hyprpaper would crash-loop without
# layer-shell): bar, wallpaper, notifications and polkit agent start from
# the hyprland.start hook through `uwsm app`, hypridle from UWSM's
# Hyprland-only target.
#
# Look and keys follow the GNOME session: Adwaita dark with the slate accent,
# a black top bar with the clock in the middle, the same wallpaper, no
# animations, and GNOME's bindings where Hyprland has an equivalent.
{
  den.aspects.hyprland.provides.to-users.homeManager =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      app = cmd: "uwsm app -- ${cmd}";
      lock = "pidof hyprlock || hyprlock";
      terminal = "ghostty";
      launcher = "fuzzel --launch-prefix='uwsm app -- '";

      # Hyprland's Lua config: hl.bind(keys, dispatcher[, options]), where the
      # dispatcher is a Lua expression such as hl.dsp.window.close().
      toLua = lib.generators.toLua { };
      lua = lib.generators.mkLuaInline;
      bind = keys: dispatcher: opts: {
        _args = [
          keys
          (lua dispatcher)
        ]
        ++ lib.optional (opts != { }) opts;
      };
      exec = cmd: "hl.dsp.exec_cmd(${toLua cmd})";
      focusWorkspace = ws: "hl.dsp.focus({ workspace = ${toLua ws} })";
      moveToWorkspace = ws: "hl.dsp.window.move({ workspace = ${toLua ws} })";
      # cyclenext + bringactivetotop on one key, so floating windows come forward.
      cycle = next: ''
        function()
          hl.dispatch(hl.dsp.window.cycle_next({ next = ${lib.boolToString next} }))
          hl.dispatch(hl.dsp.window.bring_to_top())
        end'';
      # Old-style `hyprctl dispatch <name> <args>` is gone; it now takes Lua.
      dispatch = expr: "hyprctl dispatch ${lib.escapeShellArg expr}";
      dpmsOn = ''hl.dsp.dpms({ action = "on" })'';

      # The GNOME wallpaper (org.gnome.desktop.background picture-uri). Kept out of
      # the repo; both sessions read the same file.
      wallpaper = "${config.home.homeDirectory}/.config/background";

      # Adwaita dark palette and GNOME's "slate" accent.
      colors = {
        accent = "6f8396";
        bg = "222226";
        popup = "36363a";
        fg = "ffffff";
        dim = "c0bfbc";
      };
      font = "Adwaita Sans";
    in
    {
      wayland.windowManager.hyprland = {
        enable = true;
        package = null;
        portalPackage = null;
        # Hyprland 0.57 reads only hyprland.lua and parses any config as Lua;
        # hyprlang (hyprland.conf) is gone.
        configType = "lua";
        # UWSM owns the session and environment import.
        systemd.enable = false;

        # Each attribute renders as hl.<name>(...); see the home-manager option docs.
        settings = {
          monitor = {
            output = "";
            mode = "preferred";
            position = "auto";
            scale = "auto";
          };

          config = {
            input = {
              # GNOME input sources: gb+colemak first, plain gb second (Super+Space).
              kb_layout = "gb,gb";
              kb_variant = "colemak,";
              kb_options = "terminate:ctrl_alt_bksp,lv3:ralt_switch";
              # GNOME focus-mode 'click': hovering scrolls, clicking focuses.
              follow_mouse = 2;
              touchpad = {
                natural_scroll = true;
                tap_to_click = true;
                tap_and_drag = true;
                disable_while_typing = true;
                # click-method 'fingers'
                clickfinger_behavior = true;
              };
            };

            # one-window-wonderland ran with gap-size=0 and undecorated windows, so
            # tiles meet edge to edge with only a thin accent line on the focused one.
            general = {
              gaps_in = 0;
              gaps_out = 0;
              border_size = 1;
              col = {
                active_border = "rgb(${colors.accent})";
                inactive_border = "rgba(00000000)";
              };
              layout = "dwindle";
            };

            decoration = {
              rounding = 0;
              shadow.enabled = false;
              blur.enabled = false;
            };

            # org.gnome.desktop.interface enable-animations=false
            animations.enabled = false;

            misc = {
              disable_hyprland_logo = true;
              disable_splash_rendering = true;
              background_color = "rgb(000000)";
              focus_on_activate = true;
            };
          };

          # GNOME's three-finger swipe between workspaces.
          gesture = {
            fingers = 3;
            direction = "horizontal";
            action = "workspace";
          };

          on = {
            _args = [
              "hyprland.start"
              (lua ''
                function()
                ${
                  lib.concatMapStrings (cmd: "  hl.exec_cmd(${toLua (app cmd)})\n") [
                    "hyprpaper"
                    "waybar"
                    "mako"
                    # Wi-Fi and VPN menu in the waybar tray; --indicator for SNI (no XEmbed).
                    "nm-applet --indicator"
                    "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent"
                  ]
                }end'')
            ];
          };

          bind = [
            # Tapping Super alone opens the launcher, like GNOME's overlay key.
            (bind "SUPER + SUPER_L" (exec launcher) { release = true; })

            # GNOME custom keybinding and defaults
            (bind "SUPER + Return" (exec (app "emacsclient -r -a ''")) { })
            (bind "CTRL + ALT + T" (exec (app terminal)) { })
            (bind "SUPER + A" (exec launcher) { })
            (bind "SUPER + Space" (exec "hyprctl switchxkblayout all next") { })
            (bind "SUPER + C" (exec "loginctl lock-session") { })
            (bind "SUPER + Q" "hl.dsp.window.close()" { })
            (bind "ALT + F4" "hl.dsp.window.close()" { })
            (bind "SUPER + SHIFT + E" (exec "uwsm stop") { })

            # Window switching
            (bind "ALT + Tab" (cycle true) { })
            (bind "ALT + SHIFT + Tab" (cycle false) { })
            (bind "SUPER + Tab" (cycle true) { })

            # Super+Up maximises (tiling-assistant tile-maximize); F goes fullscreen.
            (bind "SUPER + Up" ''hl.dsp.window.fullscreen({ mode = "maximized" })'' { })
            (bind "SUPER + F" "hl.dsp.window.fullscreen()" { })
            (bind "SUPER + V" ''hl.dsp.window.float({ action = "toggle" })'' { })
            (bind "SUPER + P" "hl.dsp.window.pseudo()" { })
            (bind "SUPER + J" ''hl.dsp.layout("togglesplit")'' { })

            # GNOME workspace navigation
            (bind "SUPER + Page_Up" (focusWorkspace "e-1") { })
            (bind "SUPER + Page_Down" (focusWorkspace "e+1") { })
            (bind "SUPER + SHIFT + Page_Up" (moveToWorkspace "e-1") { })
            (bind "SUPER + SHIFT + Page_Down" (moveToWorkspace "e+1") { })
            (bind "SUPER + mouse_down" (focusWorkspace "e+1") { })
            (bind "SUPER + mouse_up" (focusWorkspace "e-1") { })

            # Screenshots: region to clipboard, full screen to clipboard
            (bind "Print" (exec ''grim -g "$(slurp)" - | wl-copy'') { })
            (bind "SHIFT + Print" (exec "grim - | wl-copy") { })

            # Move and resize with Super + left/right drag.
            (bind "SUPER + mouse:272" "hl.dsp.window.drag()" { mouse = true; })
            (bind "SUPER + mouse:273" "hl.dsp.window.resize()" { mouse = true; })
          ]
          # Super+Left/Right moved windows into halves under tiling-assistant;
          # moving the tile is the nearest match. Focus moves with Super+Alt.
          ++
            map (dir: bind "SUPER + ${dir}" ''hl.dsp.window.move({ direction = "${lib.toLower dir}" })'' { })
              [
                "Left"
                "Right"
                "Down"
              ]
          ++
            map (dir: bind "SUPER + ALT + ${dir}" ''hl.dsp.focus({ direction = "${lib.toLower dir}" })'' { })
              [
                "Left"
                "Right"
                "Up"
                "Down"
              ]
          ++ lib.concatMap (
            n:
            let
              key = toString (lib.mod n 10);
            in
            [
              (bind "SUPER + ${key}" (focusWorkspace n) { })
              (bind "SUPER + SHIFT + ${key}" (moveToWorkspace n) { })
            ]
          ) (lib.range 1 10)
          # Media keys work on the lock screen; volume and brightness repeat.
          ++
            map
              (
                b:
                bind b.key (exec b.cmd) {
                  locked = true;
                  repeating = true;
                }
              )
              [
                {
                  key = "XF86AudioRaiseVolume";
                  cmd = "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+";
                }
                {
                  key = "XF86AudioLowerVolume";
                  cmd = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
                }
                {
                  key = "XF86MonBrightnessUp";
                  cmd = "brightnessctl set 5%+";
                }
                {
                  key = "XF86MonBrightnessDown";
                  cmd = "brightnessctl set 5%-";
                }
              ]
          ++ map (b: bind b.key (exec b.cmd) { locked = true; }) [
            {
              key = "XF86AudioMute";
              cmd = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
            }
            {
              key = "XF86AudioMicMute";
              cmd = "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
            }
            {
              key = "XF86AudioPlay";
              cmd = "playerctl play-pause";
            }
            {
              key = "XF86AudioPause";
              cmd = "playerctl pause";
            }
            {
              key = "XF86AudioNext";
              cmd = "playerctl next";
            }
            {
              key = "XF86AudioPrev";
              cmd = "playerctl previous";
            }
          ];
        };
      };

      # Read by UWSM only when it starts Hyprland, so GNOME never sees these.
      # Aquamarine opens the Intel iGPU first (it drives the panel and renders in
      # PRIME offload mode), then the NVIDIA card, which owns every external port
      # (DP-1, DP-2, HDMI-A-1). Aquamarine only hotplugs connectors on cards it
      # opened at startup, so the NVIDIA card stays open for the whole session,
      # at the cost of keeping it out of D3 sleep. The by-path names hold colons,
      # which AQ_DRM_DEVICES uses as a separator, so resolve them.
      # GTK apps pick up Adwaita dark, fonts and the accent from the same dconf
      # GNOME writes, via the settings portal; only the cursor needs spelling out.
      xdg.configFile."uwsm/env-hyprland".text = ''
        export AQ_DRM_DEVICES="$(readlink -f /dev/dri/by-path/pci-0000:00:02.0-card):$(readlink -f /dev/dri/by-path/pci-0000:01:00.0-card)"
        export XCURSOR_THEME=Adwaita
        export XCURSOR_SIZE=24
        # GNOME's IBus is not running here (see the autostart override below), so
        # let apps use the compositor's text input instead of looking for it.
        unset GTK_IM_MODULE QT_IM_MODULE XMODIFIERS
      '';

      # GNOME enables IBus system-wide; its XDG autostart entry skips only GNOME and
      # KDE, so under Hyprland it starts as a bare XIM daemon and warns that it
      # must be started from the desktop session. Hide it; GNOME starts IBus itself.
      xdg.configFile."autostart/ibus-daemon.desktop".text = ''
        [Desktop Entry]
        Hidden=true
      '';

      # Written by hand rather than through services.hyprpaper, whose unit is
      # wanted by graphical-session.target and would start under GNOME as well.
      xdg.configFile."hypr/hyprpaper.conf".text = ''
        splash = false
        ipc = false

        wallpaper {
          monitor =
          path = ${wallpaper}
          fit_mode = cover
        }
      '';

      # A GNOME Shell style top bar: black, workspace pills on the left, date and
      # clock (with seconds) in the middle, status indicators on the right.
      programs.waybar = {
        enable = true;
        settings.main = {
          layer = "top";
          position = "top";
          height = 32;
          spacing = 4;
          modules-left = [ "hyprland/workspaces" ];
          modules-center = [ "clock" ];
          modules-right = [
            "mpris"
            "tray"
            "hyprland/language"
            "network"
            "bluetooth"
            "pulseaudio"
            "battery"
          ];
          "hyprland/workspaces" = {
            format = "{icon}";
            format-icons = {
              default = "●";
              active = "●";
            };
            on-scroll-up = dispatch (focusWorkspace "e-1");
            on-scroll-down = dispatch (focusWorkspace "e+1");
          };
          "hyprland/language" = {
            format = "{variant}";
            format-gb = "en";
            format-colemak = "colemak";
          };
          clock = {
            format = "{:%a %d %b  %H:%M:%S}";
            interval = 1;
            tooltip-format = "<tt>{calendar}</tt>";
          };
          network = {
            format-wifi = "󰖩";
            format-ethernet = "󰈀";
            format-disconnected = "󰖪";
            tooltip-format-wifi = "{essid} ({signalStrength}%)";
          };
          pulseaudio = {
            format = "{icon}";
            format-muted = "󰝟";
            format-icons.default = [
              "󰕿"
              "󰖀"
              "󰕾"
            ];
            tooltip-format = "{volume}%";
            on-click = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
            on-click-right = app "pwvucontrol";
          };
          battery = {
            format = "{icon} {capacity}%";
            format-charging = "󰂄 {capacity}%";
            format-icons = [
              "󰁺"
              "󰁼"
              "󰁾"
              "󰂀"
              "󰁹"
            ];
          };
          mpris = {
            format = "{status_icon} {dynamic}";
            dynamic-len = 40;
            dynamic-order = [
              "artist"
              "title"
            ];
            status-icons = {
              playing = "󰐊";
              paused = "󰏤";
            };
            tooltip-format = "{player}: {artist} – {title}";
          };
          bluetooth = {
            format = "󰂯";
            format-off = "󰂲";
            format-disabled = "󰂲";
            format-connected = "󰂱 {num_connections}";
            tooltip-format-connected = "{device_enumerate}";
            tooltip-format-enumerate-connected = "{device_alias}";
            on-click = app "emacsclient -c -e '(bluetooth-list-devices)'";
          };
          tray.spacing = 8;
        };
        style = ''
          * {
            font-family: "${font}", "Symbols Nerd Font";
            font-size: 14px;
            font-weight: bold;
            border: none;
            border-radius: 0;
            min-height: 0;
          }

          window#waybar {
            background: #000000;
            color: #${colors.fg};
          }

          #workspaces {
            margin: 6px 8px;
            padding: 0 6px;
            border-radius: 99px;
            background: rgba(255, 255, 255, 0.12);
          }

          #workspaces button {
            padding: 0 3px;
            color: rgba(255, 255, 255, 0.55);
            background: transparent;
            font-size: 9px;
          }

          #workspaces button.active {
            color: #${colors.fg};
          }

          #workspaces button:hover {
            background: transparent;
            box-shadow: none;
            color: #${colors.fg};
          }

          #clock {
            padding: 0 12px;
            border-radius: 99px;
            margin: 4px 0;
          }

          #clock:hover,
          #network:hover,
          #bluetooth:hover,
          #mpris:hover,
          #pulseaudio:hover,
          #battery:hover {
            background: rgba(255, 255, 255, 0.12);
          }

          #tray,
          #language,
          #network,
          #bluetooth,
          #mpris,
          #pulseaudio,
          #battery {
            padding: 0 8px;
            margin: 4px 0;
            border-radius: 99px;
          }

          #battery {
            margin-right: 6px;
          }

          #battery.warning:not(.charging) {
            color: #f8e45c;
          }

          #battery.critical:not(.charging) {
            color: #ff7b63;
          }
        '';
      };

      programs.fuzzel = {
        enable = true;
        settings = {
          main = {
            font = "${font}:size=12";
            icon-theme = "Adwaita";
            terminal = "ghostty";
            lines = 10;
            width = 40;
            horizontal-pad = 16;
            vertical-pad = 12;
            inner-pad = 8;
          };
          colors = {
            background = "${colors.popup}f2";
            text = "${colors.fg}ff";
            prompt = "${colors.dim}ff";
            placeholder = "${colors.dim}ff";
            input = "${colors.fg}ff";
            match = "${colors.accent}ff";
            selection = "${colors.accent}ff";
            selection-text = "${colors.fg}ff";
            selection-match = "${colors.fg}ff";
            border = "ffffff1a";
          };
          border = {
            width = 1;
            radius = 12;
          };
        };
      };

      # GNOME Shell banners: top centre, dark card, rounded.
      services.mako = {
        enable = true;
        settings = {
          default-timeout = 5000;
          anchor = "top-center";
          margin = "8";
          width = 400;
          padding = "12";
          border-size = 1;
          border-radius = 12;
          border-color = "#ffffff1a";
          background-color = "#${colors.popup}";
          text-color = "#${colors.fg}";
          progress-color = "over #${colors.accent}";
          font = "${font} 11";
          icons = true;
          max-icon-size = 48;
        };
      };

      # GNOME-style lock screen: the wallpaper blurred and darkened, a large
      # clock with the date above it, and a pill-shaped password field.
      programs.hyprlock = {
        enable = true;
        settings = {
          general.hide_cursor = true;
          background = [
            {
              path = wallpaper;
              blur_passes = 3;
              blur_size = 8;
              brightness = 0.6;
              color = "rgb(000000)";
            }
          ];
          label = [
            {
              text = "cmd[update:1000] date +%H:%M";
              font_family = font;
              font_size = 96;
              color = "rgb(${colors.fg})";
              position = "0, 220";
              halign = "center";
              valign = "center";
            }
            {
              text = "cmd[update:60000] date '+%A %-d %B'";
              font_family = font;
              font_size = 20;
              color = "rgb(${colors.fg})";
              position = "0, 130";
              halign = "center";
              valign = "center";
            }
          ];
          input-field = [
            {
              size = "300, 44";
              position = "0, -40";
              halign = "center";
              valign = "center";
              rounding = -1;
              outline_thickness = 0;
              inner_color = "rgba(255, 255, 255, 0.15)";
              font_color = "rgb(${colors.fg})";
              check_color = "rgb(${colors.accent})";
              fail_color = "rgb(ff7b63)";
              font_family = font;
              placeholder_text = "Password";
              fade_on_empty = false;
              dots_center = true;
            }
          ];
        };
      };

      services.hypridle = {
        enable = true;
        # UWSM's per-compositor target, never reached in a GNOME session.
        systemdTarget = "wayland-session@hyprland.desktop.target";
        settings = {
          general = {
            lock_cmd = lock;
            before_sleep_cmd = "loginctl lock-session";
            after_sleep_cmd = dispatch dpmsOn;
          };
          listener = [
            {
              timeout = 300;
              on-timeout = "loginctl lock-session";
            }
            {
              timeout = 600;
              on-timeout = dispatch "hl.dsp.dpms({ action = \"off\" })";
              on-resume = dispatch dpmsOn;
            }
          ];
        };
      };

      # Media keys and the waybar mpris module act on the most recently active
      # player, which playerctld tracks.
      services.playerctld.enable = true;

      home.packages = with pkgs; [
        brightnessctl
        grim
        hyprpaper
        networkmanagerapplet # nm-applet, nm-connection-editor
        playerctl
        pwvucontrol
        slurp
        wl-clipboard
      ];
    };
}
