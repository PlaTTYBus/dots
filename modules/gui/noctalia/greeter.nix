{
  tags = [ "gui" ];

  config =
    {
      config,
      lib,
      pkgs,
      user,
      ...
    }:
    let
      cfgAutoLogin = config.services.displayManager.autoLogin;
      inherit (config.services.displayManager) sessionData;

      # autologin support for noctalia-greeter, adapted from the unmerged nixpkgs PR
      # https://github.com/NixOS/nixpkgs/pull/560780
      autoLoginCommand =
        pkgs.runCommand "noctalia-greeter-autologin-command"
          {
            nativeBuildInputs = with pkgs; [
              gnugrep
              coreutils
            ];
          }
          /* sh */ ''
            set -euo pipefail

            session="${sessionData.autologinSession}"
            sessionFile="${sessionData.desktops}/share/wayland-sessions/$session.desktop"

            if [ -f "$sessionFile" ]; then
                command="$(grep -m1 '^Exec=' "$sessionFile" | cut -d= -f2- || true)"
                desktopNames="$(grep -m1 '^DesktopNames=' "$sessionFile" | cut -d= -f2- || true)"

                if [ -n "$command" ]; then
                    envPrefix="env XDG_SESSION_TYPE=wayland"

                    if [ -n "$desktopNames" ]; then
                        desktopNames="''${desktopNames%;}"
                        desktopNames="''${desktopNames//;/:}"

                        envPrefix="$envPrefix XDG_CURRENT_DESKTOP=$desktopNames XDG_SESSION_DESKTOP=''${desktopNames%%:*}"
                    fi

                    printf '%s\n' "$envPrefix $command" >"$out"
                    exit 0
                fi
            fi

            echo "noctalia-greeter autologin: could not resolve Exec for session '$session'" >&2
            exit 1
          '';
    in
    {
      assertions = [
        {
          assertion = cfgAutoLogin.enable -> sessionData.autologinSession != null;
          message = ''
            noctalia-greeter auto-login requires services.displayManager.defaultSession to be set,
            or at least one session in services.displayManager.sessionPackages.
          '';
        }
      ];

      # block other ttys from autologin when bypassed from lockscreen
      services.getty.autologinUser = lib.mkIf (!config.custom.lock.enable) user;

      services.displayManager = {
        autoLogin.user = user;

        defaultSession = lib.mkDefault "umbriel";

        noctalia-greeter = {
          enable = true;

          cursorTheme = {
            inherit (config.custom.gtk.cursor)
              name
              package
              ;
          };

          settings = {
            appearance = {
              hide_logo = true;
              password_style = "random";
              scheme_selector_position = "hidden"; # using synced settings from noctalia, unnecessary
            };

            user.default = user;
            idle.timeout = 60;
          };

          # sync with noctalia wallpaper and colors
          passwordlessSyncUsers = [ user ];
        };
      };

      # greetd runs the initial session once on boot, the greeter afterwards
      services.greetd.settings.initial_session =
        lib.mkIf (cfgAutoLogin.enable && (cfgAutoLogin.user != null))
          {
            inherit (cfgAutoLogin) user;
            command = ''${lib.getExe pkgs.bash} -lc "${config.systemd.package}/bin/systemd-cat $(<${autoLoginCommand})"'';
          };
    };
}
