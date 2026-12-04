{
  config,
  lib,
  user,
  ...
}:
{
  options.custom = {
    symlinks = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Symlinks to create in the format { dest = src; }";
    };
  };

  config = {
    # automount disks
    programs.dconf.enable = true;
    services.gvfs.enable = true;

    # create symlink to dotfiles from /etc/nixos
    custom.symlinks = {
      "/etc/nixos" = "/home/${user}/projects/dots";
    };

    systemd.tmpfiles.settings = {
      # delete systemd coredumps older than a week
      "dots-systemd-coredump"."/var/lib/systemd/coredump"."d" = {
        mode = "0755";
        user = "root";
        group = "root";
        age = "7d";
      };

      # create symlinks
      "dots-symlinks" = lib.mapAttrs (_dest: src: {
        "L+".argument = src;
      }) config.custom.symlinks;
    };
  };
}
