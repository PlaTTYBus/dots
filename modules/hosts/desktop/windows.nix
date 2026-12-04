{
  hosts = [ "desktop" ];

  config = {
    time.hardwareClockInLocalTime = true;
    # dual boot
    boot = {
      # limine cannot search for a file, so the windows efi partition is addressed by its partition guid
      # in windows: Get-Partition | Where-Object Type -eq System | Format-List DiskNumber, Guid
      # in linux: lsblk -o NAME,PARTUUID
      loader.limine.extraEntries = ''
        /Windows 11
            protocol: efi
            path: guid(024748f4-8407-4c46-99fa-af89977749d2):/EFI/Microsoft/Boot/bootmgfw.efi
      '';
    };
  };
}
