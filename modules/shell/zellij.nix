{
  packages =
    {
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      # ctrl hjkl moves between panes, in nvim the key is passed on to zellij-nav (see neovim/_keymaps.nix),
      # which moves between splits and hands back to zellij at the edge
      # replaces the zellij default ctrl h for the move mode
      navigator = pkgs.zellijPlugins.vim-zellij-navigator;
      navigate =
        key: direction:
        /* kdl */ ''
          bind "Ctrl ${key}" {
            MessagePlugin "file:${navigator}" {
              name "move_focus"
              payload "${direction}"
            }
          }
        '';

      # tokyonight night palette, the legacy theme format maps the ansi names onto the ui elements
      configFile = pkgs.writeText "zellij-config.kdl" /* kdl */ ''
        theme "tokyonight"

        themes {
          tokyonight {
            fg "#a9b1d6"
            bg "#1a1b26"
            black "#414868"
            red "#f7768e"
            green "#9ece6a"
            yellow "#e0af68"
            blue "#7aa2f7"
            magenta "#bb9af7"
            cyan "#7dcfff"
            white "#c0caf5"
            orange "#ff9e64"
          }
        }

        // a single status line at the bottom instead of the tab and status bars
        default_layout "compact"

        ui {
          pane_frames {
            rounded_corners true
          }
        }

        // the starship symbols need a nerd font anyway
        simplified_ui false

        show_startup_tips false
        show_release_notes false

        // copies through osc52, works over ssh and without wl-copy on the cli hosts
        copy_on_select true

        scroll_buffer_size 50000

        keybinds {
          shared_except "locked" {
            ${
              lib.concatStrings [
                (navigate "h" "left")
                (navigate "j" "down")
                (navigate "k" "up")
                (navigate "l" "right")
              ]
            }
          }
        }
      '';
    in
    {
      zellij = inputs.wrappers.lib.wrapPackage {
        inherit pkgs;
        package = pkgs.zellij;
        flags = {
          "--config" = configFile;
        };
        passthru = {
          inherit configFile;
        };
      };
    };

  config =
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.custom.zellij ];

      custom.programs.print-config = {
        zellij = /* sh */ ''moor "${pkgs.custom.zellij.passthru.configFile}"'';
      };
    };
}
