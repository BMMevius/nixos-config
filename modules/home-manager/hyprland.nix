{
  config,
  pkgs,
  pkgs-unstable,
  lib,
  osConfig,
  ...
}:
let
  hostName = osConfig.networking.hostName or "";
  isWorkLaptop = hostName == "laptop-bastiaan";
in
{
  wayland.windowManager.hyprland = {
    enable = true;
    package = null;
    portalPackage = null;
    xwayland.enable = true;
    systemd.enable = false;
    configType = "hyprlang";

    # Main hyprland configuration
    settings = {
      ecosystem.no_update_news = true;

      general = {
        border_size = 2;
        gaps_in = 0;
        gaps_out = 0;
        float_gaps = 0;
        gaps_workspaces = 0;
        "col.active_border" = "rgba(33ccffff)";
        "col.inactive_border" = "rgba(bebebeff)";
        "col.nogroup_border" = "rgba(ffffaaff)";
        "col.nogroup_border_active" = "rgba(ffff00ff)";
        layout = "dwindle";
        no_focus_fallback = false;
        resize_on_border = false;
        extend_border_grab_area = 15;
        hover_icon_on_border = true;
        allow_tearing = false;
        resize_corner = 0;
        modal_parent_blocking = true;
      };

      decoration = {
        rounding = 0;
        active_opacity = 1.0;
        inactive_opacity = 1.0;
        fullscreen_opacity = 1.0;

        blur = {
          enabled = false;
          size = 3;
          passes = 1;
          ignore_opacity = false;
          new_optimizations = true;
        };

        shadow = {
          enabled = false;
          range = 4;
          render_power = 3;
          color = "rgba(1a1a1aee)";
        };
      };

      animations = {
        enabled = true;
        animation = [
          "windows,1,7,default"
          "windowsIn,1,7,default,popin 80%"
          "windowsOut,1,7,default,popin 80%"
          "windowsMove,1,7,default"
          "fade,1,7,default"
          "layers,1,7,default"
          "layersIn,1,8,default,popin 80%"
          "layersOut,1,8,default,popin 80%"
          "fadeIn,1,7,default"
          "fadeOut,1,7,default"
          "workspaces,1,6,default"
        ];
      };

      input = {
        numlock_by_default = true;
        kb_layout = "us";
        kb_variant = "";
        follow_mouse = 1;
        mouse_refocus = true;
        sensitivity = 0.0;
        accel_profile = "flat";
        touchpad = {
          natural_scroll = true;
        };
      };

      dwindle = {
        force_split = 2;
        preserve_split = true;
        smart_split = false;
        smart_resizing = false;
        split_bias = 1;
      };

      master = {
        new_status = "slave";
        mfact = 0.55;
        orientation = "left";
      };

      misc = {
        force_default_wallpaper = 0;
        disable_hyprland_logo = false;
      };

      # Keybindings
      bind = [
        "SUPER, Left, movefocus, l"
        "SUPER, Right, movefocus, r"
        "SUPER, Up, movefocus, u"
        "SUPER, Down, movefocus, d"

        "SUPER SHIFT, Left, movewindow, l"
        "SUPER SHIFT, Right, movewindow, r"
        "SUPER SHIFT, Up, movewindow, u"
        "SUPER SHIFT, Down, movewindow, d"

        "SUPER CTRL, Left, resizeactive, -50 0"
        "SUPER CTRL, Right, resizeactive, 50 0"
        "SUPER CTRL, Up, resizeactive, 0 -50"
        "SUPER CTRL, Down, resizeactive, 0 50"

        "SUPER, Q, killactive,"
        "ALT, F4, killactive,"
        "SUPER SHIFT, F, fullscreen, 0"
        "SUPER, F, togglefloating,"
        "SUPER, T, layoutmsg, togglesplit"
        "SUPER, L, exec, hyprlock"
        "SUPER, Print, exec, satty-screenshot"

        "SUPER, 1, workspace, 1"
        "SUPER, 2, workspace, 2"
        "SUPER, 3, workspace, 3"
        "SUPER, 4, workspace, 4"
        "SUPER, 5, workspace, 5"
        "SUPER, 6, workspace, 6"
        "SUPER, 7, workspace, 7"
        "SUPER, 8, workspace, 8"
        "SUPER, 9, workspace, 9"

        "SUPER SHIFT, 1, movetoworkspace, 1"
        "SUPER SHIFT, 2, movetoworkspace, 2"
        "SUPER SHIFT, 3, movetoworkspace, 3"
        "SUPER SHIFT, 4, movetoworkspace, 4"
        "SUPER SHIFT, 5, movetoworkspace, 5"
        "SUPER SHIFT, 6, movetoworkspace, 6"
        "SUPER SHIFT, 7, movetoworkspace, 7"
        "SUPER SHIFT, 8, movetoworkspace, 8"
        "SUPER SHIFT, 9, movetoworkspace, 9"

        "SUPER ALT, Left, movecurrentworkspacetomonitor, l"
        "SUPER ALT, Right, movecurrentworkspacetomonitor, r"
        "SUPER ALT, Up, movecurrentworkspacetomonitor, u"
        "SUPER ALT, Down, movecurrentworkspacetomonitor, d"

        "SUPER, S, togglespecialworkspace, magic"
        "SUPER SHIFT, S, movetoworkspace, special:magic"

        "CTRL ALT, T, exec, kitty"
        "SUPER, E, exec, dolphin"
        "SUPER, R, exec, fuzzel"
        "SUPER, V, exec, cliphist list | fuzzel --dmenu | cliphist decode | wl-copy"
      ];

      bindm = [
        "SUPER, mouse:272, movewindow"
        "SUPER, mouse:273, resizewindow"
      ];

      windowrule = [
        "match:class ^(notification)$, match:title ^(Notification)$, no_focus true"
        "match:class ^(org.pulseaudio.pavucontrol)$, float true, center true, size 800 600"
        "match:class ^(nm-connection-editor)$, float true, center true, size 980 720"
        "match:class ^(nm-wifi-picker)$, float true, center true, size 980 720"
        "match:class ^(blueman-manager)$, float true, size 900 700"
        "match:class ^(nm-applet)$, float true"
        "match:class ^(file-roller)$, float true"
        "opacity 0.95 0.95, match:class ^(kitty)$"
        "opacity 0.95 0.95, match:class ^(code)$"
      ];

      # Avoid selection-layer fade being captured in region screenshots.
      layerrule = [
        "match:namespace selection, no_anim on"
      ];

      exec-once = [
        "uwsm finalize WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE"
        "uwsm app -- ${pkgs.lxqt.lxqt-policykit}/bin/lxqt-policykit-agent"
        "uwsm app -- ${pkgs.kdePackages.kwallet-pam}/libexec/pam_kwallet_init"
        "uwsm app -- udiskie"

      ];
    };
  };

  # desk layout bullpen
  # +--------------------------+--+-------------------------------+
  # | +-----+                  |  |                               |
  # | |  1  |                  |  |                               |
  # | +-----+    +---+         |  |                               |
  # | +-----+    |   |         |  |                               |
  # | |  2  |    | 5 |+-----+  |  |  +-----++-----++-----++-----+ |
  # | +-----+    |   ||  7  |  |  |  |  9  ||  10 ||  11 ||  12 | |
  # |            +---++-----+  |  |  +-----++-----++-----++-----+ |
  # |            +---++-----+  |  |  +-----++-----++-----++-----+ |
  # | +-----+    |   ||  8  |  |  |  |  13 ||  14 ||  15 ||  16 | |
  # | |  3  |    | 6 |+-----+  |  |  +-----++-----++-----++-----+ |
  # | +-----+    |   |         |  |                               |
  # | +-----+    +---+         |  |                               |
  # | |  4  |                  |  |                               |
  # | +-----+                  |  |                               |
  # +--------------------------+--+-------------------------------+

  # desk layout sia room
  # +--------------------------+
  # | +-----++-----+           |
  # | |  1  ||  2  |+---+      |
  # | +-----++-----+|   |      |
  # | +-----++-----+| 5 |      |
  # | |  3  ||  4  ||   |      |
  # | +-----++-----++---+      |
  # +--------------------------+
  services.kanshi = {
    enable = true;
    settings = [
      {
        profile = {
          name = "desktop";
          outputs = [
            {
              criteria = "LG Electronics MP59G 0x01010101";
              status = "enable";
              mode = "1920x1080";
              position = "0,0";
            }
            {
              criteria = "Philips Consumer Electronics Company PHILIPS FTV 0x01010101";
              status = "enable";
              position = "1920,0";
            }
          ];
        };
      }
      {
        profile = {
          name = "work-laptop";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
            }
          ];
        };
      }
      {
        profile = {
          name = "sia-5";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "3840,0";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178622919239";
              status = "enable";
              position = "1920,0";
            }
            {
              criteria = "Iiyama North America PLX2783H 1155904823535";
              status = "enable";
              position = "0,0";
            }
          ];
        };
      }
      {
        profile = {
          name = "sisc1";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178621002153";
              status = "enable";
              position = "1920,0";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178621002155";
              status = "enable";
              position = "3840,0";
            }
          ];
        };
      }
      {
        profile = {
          name = "sisc2";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Philips Consumer Electronics Company PHL 243S7 UHB1829008198";
              status = "enable";
              position = "1920,0";
            }
            {
              criteria = "Philips Consumer Electronics Company PHL 243S7 UHB1713008486";
              status = "enable";
              position = "3840,0";
            }
          ];
        };
      }
      {
        profile = {
          name = "bullpen-12";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Dell Inc. DELL P2418D MY3ND96B0ATT";
              status = "enable";
              position = "1920,0";
              mode = "2560x1440";
            }
            {
              criteria = "Dell Inc. DELL P2418D MY3ND96B0CDT";
              status = "enable";
              position = "4480,0";
              mode = "2560x1440";
            }
          ];
        };
      }
      {
        profile = {
          name = "bullpen-14";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178621001721";
              status = "enable";
              position = "1920,0";
              mode = "1920x1080";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178622612563";
              status = "enable";
              position = "3840,0";
              mode = "1920x1080";
            }
          ];
        };
      }
      {
        profile = {
          name = "sia-4";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178623011005";
              status = "enable";
              position = "1920,0";
              mode = "1920x1080";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178623914147";
              status = "enable";
              position = "3840,0";
              mode = "1920x1080";
            }
          ];
        };
      }
      {
        profile = {
          name = "sia-2";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178612302636";
              status = "enable";
              position = "1920,0";
              mode = "1920x1080";
            }
            {
              criteria = "Iiyama North America PL2492H 11511027C4747";
              status = "enable";
              position = "3840,0";
              mode = "1920x1080";
            }
          ];
        };
      }
      {
        profile = {
          name = "default-one-monitor";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "*";
              status = "enable";
              mode = "1920x1080";
            }
          ];
        };
      }
      {
        profile = {
          name = "bullpen-13";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178612303602";
              status = "enable";
              position = "1920,0";
              mode = "1920x1080";
            }
            {
              criteria = "Iiyama North America PL2492HN 1178621001718";
              status = "enable";
              position = "3840,0";
              mode = "1920x1080";
            }
          ];
        };
      }
      {
        profile = {
          name = "bullpen-9";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
              mode = "1920x1080";
              scale = 1.0;
              position = "0,0";
            }
            {
              criteria = "Iiyama North America PLE2482H 1143874441629";
              status = "enable";
              position = "1920,0";
              mode = "1920x1080";
            }
            {
              criteria = "Iiyama North America PLE2482H 1143874441638";
              status = "enable";
              position = "3840,0";
              mode = "1920x1080";
            }
          ];
        };
      }
    ];
  };

  programs.waybar = {
    enable = true;
    systemd = {
      enable = true;
      targets = [ "graphical-session.target" ];
    };
    settings = {
      mainBar = {
        layer = "top";
        position = "top";
        height = 30;
        modules-left = [
          "hyprland/workspaces"
          "hyprland/window"
        ];
        modules-center = [ "clock" ];
        modules-right = [
          "tray"
          "memory"
          "pulseaudio"
        ]
        ++ lib.optionals isWorkLaptop [
          "network"
          "bluetooth"
        ];

        "hyprland/workspaces" = {
          all-outputs = true;
        };

        clock = {
          format = "{:%Y-%m-%d %H:%M}";
        };

        "tray" = {
          icon-size = 16;
          spacing = 10;
        };

        memory = {
          interval = 1;
          format = "{used} / {total} ({percentage}%)";
        };

        pulseaudio = {
          format = "{volume}% {icon}";
          format-muted = "muted ";
          format-icons = {
            headphone = "";
            hands-free = "";
            headset = "";
            phone = "";
            portable = "";
            car = "";
            default = [
              ""
              ""
              ""
            ];
          };
          on-click = "pavucontrol";
        };

        bluetooth = {
          format = "{status}";
          format-disabled = "bt off";
          format-no-controller = "no bt";
          format-off = "bt off";
          format-on = "bt on";
          format-connected = "bt {num_connections}";
          tooltip-format = "{controller_alias} {controller_address}";
          tooltip-format-connected = "{device_enumerate}";
          tooltip-format-enumerate-connected = "{device_alias} {device_address}";
          on-click = "blueman-manager";
        };

        network = {
          interval = 5;
          format-wifi = "{signalStrength}% {essid}";
          format-ethernet = "wired {ipaddr}";
          format-disconnected = "no wifi";
          tooltip-format = "{ifname} {ipaddr}/{cidr} | left click: select wifi";
          on-click = "nm-wifi-picker";
          on-click-right = "nm-connection-editor";
        };
      };
    };

    style = ''
      * {
        font-family: JetBrains Mono;
        font-size: 14px;
      }

      window#waybar {
        background: #1e1e2e;
        color: #cdd6f4;
      }

      #workspaces button {
        padding: 0 8px;
        color: #cdd6f4;
      }

      #workspaces button.active {
        color: #cba6f7;
        border-bottom: 2px solid #cba6f7;
      }

      #clock {
        padding: 0 10px;
        color: #cdd6f4;
        font-weight: bold;
      }

      #memory, #pulseaudio, #tray {
        padding: 0 10px;
        margin: 0 4px;
        background-color: #383c4a;
        border-radius: 4px;
      }
    '';
  };

  # Clipboard history daemons. wl-paste --watch without --type defaults to text/plain
  # and silently ignores binary MIME types, so two separate watchers are required:
  # one for text and one for images (catches image/png from satty-screenshot).
  systemd.user.services.cliphist-text = {
    Unit = {
      Description = "cliphist text clipboard watcher";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session-pre.target" ];
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.wl-clipboard}/bin/wl-paste --type text --watch ${pkgs.cliphist}/bin/cliphist store";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };

  systemd.user.services.cliphist-image = {
    Unit = {
      Description = "cliphist image clipboard watcher";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session-pre.target" ];
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.wl-clipboard}/bin/wl-paste --type image --watch ${pkgs.cliphist}/bin/cliphist store";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };

  # Ensure nm-applet (NetworkManager secret agent) is running early
  systemd.user.services.nm-applet = {
    Unit = {
      Description = "Network Manager applet (secret agent for Wi-Fi keyring storage)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session-pre.target" ];
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.networkmanagerapplet}/bin/nm-applet";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  # Install additional hyprland-related tools
  home.packages =
    let
      nmWifiPicker = pkgs.writeShellScriptBin "nm-wifi-picker" ''
        #!${pkgs.bash}/bin/bash
        set -euo pipefail

        # Wait for nm-applet (secret agent) to be ready on D-Bus
        for i in {1..30}; do
          if ${pkgs.procps}/bin/pgrep -x nm-applet >/dev/null; then
            break
          fi
          if [ $i -eq 30 ]; then
            echo "Warning: nm-applet secret agent not ready, passwords may be requested." >&2
          fi
          sleep 0.1
        done

        ${pkgs.kitty}/bin/kitty --class nm-wifi-picker -e ${pkgs.networkmanager}/bin/nmtui connect || exit 0

        active_conn=""
        while IFS=: read -r name type; do
          if [ "$type" = "802-11-wireless" ]; then
            active_conn="$name"
            break
          fi
        done < <(${pkgs.networkmanager}/bin/nmcli -t -f NAME,TYPE connection show --active)

        if [ -n "$active_conn" ]; then
          # Keep Wi-Fi secrets in the running secret agent (KWallet via nm-applet).
          ${pkgs.networkmanager}/bin/nmcli connection modify "$active_conn" 802-11-wireless-security.psk-flags 1
        fi
      '';
      sattyScreenshot = pkgs.writeShellScriptBin "satty-screenshot" ''
        #!${pkgs.bash}/bin/bash
        set -euo pipefail
        SCREENSHOTS_DIR="$HOME/Pictures/Screenshots"
        mkdir -p "$SCREENSHOTS_DIR"
        DEST="$SCREENSHOTS_DIR/%Y-%m-%d_%H-%M-%S.png"

        # Use hyprshot with raw output piped directly to Satty for fast capture
        # and annotation. The -r flag outputs raw image data to stdout.
        ${pkgs.hyprshot}/bin/hyprshot -m region -r -s 2>/dev/null | ${pkgs.satty}/bin/satty \
            --filename - \
            --output-filename "$DEST" \
            --copy-command "${pkgs.wl-clipboard}/bin/wl-copy --type image/png" \
            --actions-on-enter save-to-clipboard,save-to-file \
            --actions-on-escape exit
      '';
    in
    with pkgs;
    [
      pavucontrol # GUI for audio inputs/outputs dropdown
      lxqt.lxqt-policykit # Required for mounting disks without root privileges
      hyprlock
      hypridle
      kitty
      fuzzel
      networkmanagerapplet
      nmWifiPicker
      sattyScreenshot
      udiskie
      hyprshot
      satty
      cliphist
      wl-clipboard
    ]
    ++ lib.optionals isWorkLaptop [
      blueman
    ];

  xdg.configFile."satty/config.toml".text = ''
    [general]
    actions-on-escape = ["exit"]
  '';

  xdg.configFile."kitty/kitty.conf".text = ''
    remember_window_size no
  '';
}
