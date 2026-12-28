{
  tags = [ "gui" ];

  config =
    {
      config,
      lib,
      user,
      ...
    }:
    {
      options.custom = {
        gtk = {
          bookmarks = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            example = [ "/home/jane/Documents" ];
            description = "File browser bookmarks.";
          };
        };
      };

      config = {
        custom.gtk.bookmarks = [
          "/home/${user}/Downloads"
          "/home/${user}/projects"
          "/home/${user}/projects/dots"
          "/home/${user}/Documents"
          "/home/${user}/Pictures/Wallpapers"
        ];

        # luciole pins and gtk file dialogs both read this file
        # NOTE: it is a read-only link to the store, so pins changed inside luciole are not saved
        hj.xdg = {
          config.files."gtk-3.0/bookmarks".text = lib.concatMapStringsSep "\n" (
            b: "file://${b}"
          ) config.custom.gtk.bookmarks;
        };
      };
    };
}
