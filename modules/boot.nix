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
            # hide the ugly semi-transparent box
            extraConfig = ''
              term_background: FF000000
              term_background_bright: FF000000
            '';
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
