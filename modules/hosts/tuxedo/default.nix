{
  hosts = [ "tuxedo" ];

  config =
    { lib, pkgs, ... }:
    {
      custom = {
        hardware = {
          monitors = [
            {
              name = "eDP-1";
              width = 2880;
              height = 1800;
              refreshRate = "120.000";
              scale = 2.0;
              # lowers the refresh rate on an idle desktop to save power
              vrr = "always";
              workspaces = [
                1
                2
                3
                4
                5
                6
                7
                8
                9
              ];
              hdr = true;
            }
          ];
        };
        programs = {
          btop.settings = {
            custom_gpu_name0 = "AMD Radeon 780M";
          };

          umbriel.settings = {
            general = {
              autostart = [ "${lib.getExe pkgs.brightnessctl} s 60%" ];
              # x11 apps and games render at 2880x1800 instead of being upscaled, needs a restart
              xwayland_native_resolution = true;
            };
          };
        };
      };

      networking.hostId = "e08abb5a"; # required for zfs

      # media datasets on the second, slower nvme
      custom.zfs.tank.pool = "ztank";

      # touchpad support
      services.libinput.enable = true;

      # disable thumbprint reader
      services.fprintd.enable = false;
    };
}
