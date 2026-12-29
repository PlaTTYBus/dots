{
  hosts = [ "tuxedo" ];

  config =
    {
      config,
      pkgs,
      user,
      ...
    }:
    let
      # steam sees this directory as its home, games are in .local/share/Steam below it
      # it has its own dataset, so games are not part of the zroot/home snapshots (neither are local saves)
      steamHome = "/var/lib/steam";
      steamDataset = "zroot/steam";
      # menu entries and icons of installed games stay in the real home, so the launcher finds them
      sharedDirs = [
        "/home/${user}/.local/share/applications"
        "/home/${user}/.local/share/icons/hicolor"
      ];
    in
    {
      programs.steam = {
        enable = true;
        # get rid of ~/.steam directory:
        # https://github.com/ValveSoftware/steam-for-linux/issues/1890#issuecomment-2367103614
        package = pkgs.steam.override {
          # bwrap fails on missing directories, also when started from a directory that is not in steamHome
          extraPreBwrapCmds = ''
            mkdir -p ${toString sharedDirs}
            cd
          '';
          extraBwrapArgs = [
            "--bind ${steamHome} $HOME"
          ]
          ++ map (dir: "--bind ${dir} ${dir}") sharedDirs
          ++ [
            "--unsetenv XDG_CACHE_HOME"
            "--unsetenv XDG_CONFIG_HOME"
            "--unsetenv XDG_DATA_HOME"
            "--unsetenv XDG_STATE_HOME"
          ];
          # open links in the browser outside of the sandbox, inside it would start with an empty profile
          extraEnv.NIXOS_XDG_OPEN_USE_PORTAL = "1";
        };

        extraCompatPackages = with pkgs; [
          proton-ge-bin
        ];
      };

      # proton games would open as a tiled window with half of the screen width
      custom.programs.umbriel.settings.window_rule = [
        {
          match.app_id = "^steam_app_[0-9]+$";
          default_fullscreen = true;
        }
      ];

      # faster windows synchronization primitives for proton, the module is not loaded on demand
      boot.kernelModules = [ "ntsync" ];

      fileSystems.${steamHome} = {
        device = steamDataset;
        fsType = "zfs";
        options = [
          "nofail"
          "x-systemd.requires=zfs-create-steam.service"
          "x-systemd.after=zfs-create-steam.service"
        ];
      };

      systemd.services = {
        zfs-create-steam = {
          unitConfig.DefaultDependencies = false;
          after = [ "zfs-import.target" ];
          path = [ config.boot.zfs.package ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          # large sequential files
          script = ''
            zfs list -H -o name ${steamDataset} >/dev/null 2>&1 ||
              zfs create -o mountpoint=legacy -o recordsize=1M ${steamDataset}
          '';
        };

        # a freshly mounted dataset belongs to root
        steam-home-owner = {
          wantedBy = [ "multi-user.target" ];
          unitConfig.RequiresMountsFor = [ steamHome ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = "chown ${user}:users ${steamHome}";
        };
      };
    };
}
