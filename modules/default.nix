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

      # trash directory at the root of each zfs dataset, programs such as luciole error without it
      # D also empties it on every boot
      # NOTE: 1000 is the uid nixos assigns to the first normal user, users.users.<user>.uid is not set
      "dots-trash-dirs" =
        config.fileSystems
        |> lib.filterAttrs (_: fs: fs.fsType == "zfs" && !(lib.hasPrefix "/nix" fs.mountPoint))
        |> lib.mapAttrs' (
          _: fs:
          lib.nameValuePair "${fs.mountPoint}/.Trash-1000" {
            D = {
              mode = "0700";
              inherit user;
              group = "users";
            };
          }
        );

      # create symlinks
      "dots-symlinks" = lib.mapAttrs (_dest: src: {
        "L+".argument = src;
      }) config.custom.symlinks;
    };
  };
}
