{
  config,
  pkgs,
  lib,
  inputs,
  ...
}: let
  bongo = pkgs.runCommand "bongo" {} ''
    mkdir -p $out
    cp ${./bongo}/*.png $out/
  '';

  bongoPath = builtins.unsafeDiscardStringContext "${bongo}";

  hyprPkgs = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  hyprlandPkg = hyprPkgs.hyprland;

  hyprBongocat = hyprPkgs.callPackage ./hypr-bongocat.nix {
    mkHyprlandPlugin = hyprPkgs.hyprlandPlugins.mkHyprlandPlugin;
  };

  hyprBongocatPath = builtins.unsafeDiscardStringContext "${hyprBongocat}/lib/libhypr-bongocat.so";

  # xdg-desktop-portal-hyprland patched with RemoteDesktop portal
  # Upstream: https://github.com/hyprwm/xdg-desktop-portal-hyprland/pull/428
  portalPackage = pkgs.xdg-desktop-portal-hyprland.overrideAttrs (old: {
    version = "1.4.1+remotedesktop";
    src = pkgs.fetchFromGitHub {
      owner = "raj45681";
      repo = "xdg-desktop-portal-hyprland";
      rev = "f6950332ecf59c6c296a0642c4890b0916c0af21";
      hash = "sha256-4va6QA4uBZRr3ZRCS+jxmM4ucywq2PcVQuRdnZhCHxI=";
    };
    buildInputs = (old.buildInputs or []) ++ [pkgs.libei pkgs.qt6.qtbase];
    nativeBuildInputs = (old.nativeBuildInputs or []) ++ [pkgs.qt6.wrapQtAppsHook];
    postPatch = ''
      substituteInPlace src/shared/Eis.cpp \
        --replace-fail 'eis_client_get_name(eisClient)' '(eis_client_get_name(eisClient) ?: "(unnamed)")' \
        --replace-fail 'eis_device_get_name(device)' '(eis_device_get_name(device) ?: "(unnamed)")'

      substituteInPlace src/portals/RemoteDesktop.cpp \
        --replace-fail 'PSESSION->eis->setVirtualKeyboard(PSESSION->keyboard);' 'PSESSION->eis->setVirtualKeyboard(PSESSION->keyboard); PSESSION->eis->setKeymap({.fd = keymap.fd, .size = keymap.size});'

      substituteInPlace src/shared/Eis.cpp \
        --replace-fail 'if (keymap.fd != 0) {' 'if (keymap.fd >= 0 && keymap.size > 0) {'

      substituteInPlace src/shared/Eis.cpp \
        --replace-fail 'sendModifiers(depressed, 0, locked, 3)' 'sendModifiers(depressed, 0, locked, 0)'

      substituteInPlace src/shared/Eis.cpp \
        --replace-fail 'virtualPointer->sendMotion(0, eis_event_pointer_get_dx(e), eis_event_pointer_get_dy(e));' 'virtualPointer->sendMotion(0, wl_fixed_from_double(eis_event_pointer_get_dx(e)), wl_fixed_from_double(eis_event_pointer_get_dy(e)));'
    '';
  });
in {
  options = {hyprland.enable = lib.mkEnableOption "Enables Hyprland";};

  config = lib.mkIf config.hyprland.enable {
    # Enable Hyprland XDG portal
    xdg.portal = {
      enable = true;
      config = {
        common = {
          default = ["hyprland"];
        };
      };
    };

    xdg.configFile = {
      "hypr/hyprsplit/init.lua".text = builtins.readFile "${inputs.hyprsplit}/init.lua";
      "hypr/hypr-bongocat/bongo/both.png".source = ./bongo/both.png;
      "hypr/hypr-bongocat/bongo/left.png".source = ./bongo/left.png;
      "hypr/hypr-bongocat/bongo/right.png".source = ./bongo/right.png;
      "hypr/hypr-bongocat/bongo/none.png".source = ./bongo/none.png;
    };

    wayland.windowManager.hyprland = {
      enable = true;
      package = hyprlandPkg;
      portalPackage = portalPackage;
      configType = "lua";
      xwayland.enable = true;

      extraConfig = ''
        hl.plugin.load("${hyprBongocatPath}")

        -- Settings
        hl.config({
          general = {
            gaps_in = 4,
            gaps_out = 8,
            border_size = 2,

            col = {
              active_border = "rgb(dc4058)",
              inactive_border = "rgb(42292d)",
            },

            layout = "dwindle",

            allow_tearing = false,
          },

          input = {
            kb_layout = "us",

            follow_mouse = 1,
            mouse_refocus = false,
            accel_profile = "flat",
            touchpad = { natural_scroll = true },

            sensitivity = 0.2,
          },

          decoration = {
            rounding = 0,

            blur = {
              enabled = true,
              size = 3,
              passes = 5,
              new_optimizations = true,
              ignore_opacity = true,
              xray = false,
              popups = true,
            },

            shadow = {
              enabled = false,
              range = 4,
              render_power = 3,
              color = "rgba(1a1a1aee)",
            },
          },

          animations = { enabled = true },
          misc = { force_default_wallpaper = 0 },
          debug = { vfr = true },
          plugin = {
            hypr_bongocat = {
              size = {100, 0},
              pos = {0, -31},
              origin = {1, 0},
              imgs = "${bongoPath}",
            },
          },
        })

        hl.device({ name = "wacom-intuos-pro-m-pen", output = "DP-1" })

        -- Monitors
        hl.monitor({ output = "eDP-1", mode = "2560x1600@240", position = "0x0", scale = 1 })
        hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "2560x0", scale = 1 })
        hl.monitor({ output = "DP-1", mode = "1920x1080@144", position = "4480x0", scale = 1 })
        hl.monitor({ output = "DP-3", mode = "preferred", position = "auto", scale = 1 })
        hl.monitor({ output = "DP-4", mode = "preferred", position = "auto", scale = 1 })

        -- Animations
        hl.curve("myBezier", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.05} } })
        hl.animation({ leaf = "windows", enabled = true, speed = 7, bezier = "myBezier" })
        hl.animation({ leaf = "windowsOut", enabled = true, speed = 7, bezier = "default", style = "popin 80%" })
        hl.animation({ leaf = "border", enabled = true, speed = 10, bezier = "default" })
        hl.animation({ leaf = "borderangle", enabled = true, speed = 8, bezier = "default" })
        hl.animation({ leaf = "fade", enabled = true, speed = 7, bezier = "default" })
        hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "default" })

        -- Window rules
        hl.window_rule({
          match = { class = "^(com-group_finity-mascot-Main)$" },
          float = true,
          no_blur = true,
          no_shadow = true,
          border_size = 0,
        })
        hl.window_rule({
          match = { class = "^(Shijima-Qt)$" },
          float = true,
          no_blur = true,
          no_shadow = true,
          border_size = 0,
        })

        -- Layer rules
        hl.layer_rule({ match = { namespace = "waybar" }, blur = true })
        hl.layer_rule({ match = { namespace = "wofi" }, blur = true })

        local mod = "SUPER"

        local hs = require("hyprsplit")
        hs.config({ num_workspaces = 7, persistent_workspaces = true })

        -- Application actions
        hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd("kitty"))
        hl.bind(mod .. " + SHIFT + C", hl.dsp.window.close())
        hl.bind(mod .. " + Escape", hl.dsp.exit())
        hl.bind(mod .. " + F", hl.dsp.exec_cmd("nemo"))
        hl.bind(mod .. " + V", hl.dsp.window.float())
        hl.bind(mod .. " + R", hl.dsp.exec_cmd("wofi"))
        hl.bind(mod .. " + P", hl.dsp.window.pseudo()) -- dwindle
        hl.bind(mod .. " + J", hl.dsp.layout("togglesplit")) -- dwindle
        hl.bind(mod .. " + B", hl.dsp.exec_cmd("qutebrowser"))
        hl.bind(mod .. " + SHIFT + F", hl.dsp.exec_cmd("firefox"))
        hl.bind(mod .. " + S", hl.dsp.exec_cmd("hyprshot -m region -f screenshot.png"))
        hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("hyprshot -m window -f screenshot.png"))
        hl.bind(mod .. " + D", hl.dsp.exec_cmd("record-region"))
        hl.bind(mod .. " + SHIFT + D", hl.dsp.exec_cmd("record-window"))
        hl.bind(mod .. " + SHIFT + CTRL + D", hl.dsp.exec_cmd("pkill -INT wf-recorder"))
        hl.bind(mod .. " + SHIFT + X", hl.dsp.exec_cmd("hyprpicker -an"))

        -- System actions
        hl.bind(mod .. " + M", hl.dsp.window.fullscreen())
        hl.bind(mod .. " + SHIFT + M", hl.dsp.exec_cmd("toggle-mic"))
        hl.bind(mod .. " + SHIFT + Q", hl.dsp.exec_cmd("systemctl suspend"))
        hl.bind(mod .. " + SHIFT + equal", hl.dsp.exec_cmd("hyprctl keyword monitor eDP-1, 2560x1600, auto, 1.6"))
        hl.bind(mod .. " + SHIFT + minus", hl.dsp.exec_cmd("hyprctl keyword monitor eDP-1, 2560x1600, auto, 1"))
        hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"))
        hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set +5%"))
        hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("amixer set Capture nocap"))
        hl.bind("XF86Launch1", hl.dsp.exec_cmd("amixer set Capture cap"))
        hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("amixer sset Master 5%+"))
        hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("amixer sset Master 5%-"))

        -- Focus and workspace movement
        hl.bind(mod .. " + left", hl.dsp.focus({ direction = "left" }))
        hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
        hl.bind(mod .. " + up", hl.dsp.focus({ direction = "up" }))
        hl.bind(mod .. " + down", hl.dsp.focus({ direction = "down" }))

        -- Switch workspaces
        for i = 1, 10 do
          local key = i % 10
          hl.bind(mod .. " + " .. key, hs.dsp.focus({ workspace = i }))
        end

        -- Move active window to a workspace
        for i = 1, 10 do
          local key = i % 10
          hl.bind(mod .. " + SHIFT + " .. key, hs.dsp.window.move({ workspace = i, follow = false }))
        end

        hl.bind(mod .. " + SHIFT + g", hs.dsp.grab_rogue_windows())

        -- Special workspaces
        hl.bind(mod .. " + N", hl.dsp.workspace.toggle_special("magic"))
        hl.bind(mod .. " + SHIFT + N", hl.dsp.window.move({ workspace = "special:magic" }))

        -- Scroll through workspaces
        hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
        hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

        -- Move/resize windows
        hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
        hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

        -- Launch services
        hl.on("hyprland.start", function()
          hl.exec_cmd("systemctl --user start hyprpolkitagent")
          hl.exec_cmd("nm-applet --indicator")
          hl.exec_cmd("waybar")
          hl.exec_cmd("swaync")
          hl.exec_cmd("syncthing")
        end)
      '';
    };

    # Set session variables
    home.extraDependencies = [hyprBongocat bongo];

    home.sessionVariables = {
      WLR_NO_HARDWARE_CURSORS = "1";
      NIXOS_OZONE_WL = "1";
    };

    home.packages = with pkgs; [
      hyprpolkitagent
      hyprpicker
      hyprshot
      hyprcursor
      libnotify
      swaynotificationcenter
      wl-clipboard
      brightnessctl
      xcur2png
      wev
    ];
  };
}
