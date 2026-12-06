{
  config =
    { lib, ... }:
    {
      # Bootloader.
      boot = {
        # always allow booting from usb (restrict in BIOS at least on mobile)
        initrd.availableKernelModules = [ "uas" ];
        loader = {
          efi = {
            canTouchEfiVariables = true;
            efiSysMountPoint = "/boot";
          };
          limine = {
            enable = true;
            style = {
              wallpapers = [ ./boot-wall.jpg ];
              wallpaperStyle = "stretched";
              interface = {
                branding = "NixOS";
                brandingColor = "A6D189";
                helpColor = "81C8BE";
                helpColorBright = "E5C890";
              };
              graphicalTerminal = {
                # translucent dark box over the wallpaper (TT = transparency, 00 opaque .. FF clear)
                background = "40101810";
                foreground = "D8E4D0";
                brightBackground = "40263326";
                brightForeground = "F2F7EE";
                palette = "101810;E78284;A6D189;E5C890;8CAAEE;F4B8E4;81C8BE;C6D0C0";
                brightPalette = "4A5A48;EA999C;B9E0A0;F0D8A8;A0BEF5;F7C8EC;99D9CF;F2F7EE";
                margin = 64;
                marginGradient = 24;
              };
            };
          };
          timeout = 5;
        };
        supportedFilesystems.ntfs = true;
        
        kernel.sysctl = {
          "vm.swappiness" = 180;
          "vm.page-cluster" = 0;
        };
      };

      # live tree of the systemd jobs while booting and shutting down, also asks for the zfs passphrase
      services.bootvine.enable = true;

      # faster boot times
      systemd.services.NetworkManager-wait-online.wantedBy = lib.mkForce [ ];

      # reduce journald logs
      services.journald.settings.Journal.SystemMaxUse = "50M";
    };
}
