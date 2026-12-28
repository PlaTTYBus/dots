{
  packages =
    {
      inputs,
      lib,
      pkgs,
      system,
      ...
    }:
    {
      luciole =
        assert lib.assertMsg (
          !(pkgs ? luciole) || lib.versionOlder pkgs.luciole.version "1.4.0"
        ) "luciole >= 1.4.0 is in nixpkgs, remove the luciole input";
        inputs.luciole.packages.${system}.default.overrideAttrs (o: {
          patches = (o.patches or [ ]) ++ [
            # fix(navigation): openIn* for directory symlinks
            (pkgs.fetchpatch {
              url = "https://github.com/iynaix/luciole/commit/c50757223693da603e8ab1bb954cb51a8681d58b.patch";
              hash = "sha256-SRikgYj2lt9fM47BR4qc73YB+kQSe82/zLQ/c7feiTg=";
            })
          ];
        });
    };

  tags = [ "gui" ];

  config =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      desktop = "dev.noctalia.luciole.desktop";
      # luciole passes the selected paths as arguments, none from the folder background menu
      script =
        name: runtimeInputs: cmd:
        lib.getExe (
          pkgs.writeShellApplication {
            inherit name runtimeInputs;
            text = /* sh */ ''
              if [ "$#" -eq 0 ]; then
                set -- "$PWD"
              fi
              exec ${cmd}
            '';
          }
        );
    in
    {
      environment.systemPackages = [
        pkgs.custom.luciole
      ];

      hj.xdg.config.files."luciole/config.toml".source = ./luciole.toml;

      xdg = {
        # luciole opens terminals through the xdg-terminal-exec spec, "F4" or "Open Terminal Here"
        terminal-exec = {
          enable = true;
          settings = {
            default = [ config.custom.programs.terminal.desktop ];
          };
        };

        # luciole browses, creates and extracts archives itself
        mime.defaultApplications = {
          "inode/directory" = desktop;
          "application/zip" = desktop;
          "application/vnd.rar" = desktop;
          "application/x-7z-compressed" = desktop;
          "application/x-bzip2-compressed-tar" = desktop;
          "application/x-tar" = desktop;
        };

        portal = {
          enable = true;
          extraPortals = [
            pkgs.custom.luciole
            pkgs.xdg-desktop-portal-gtk
          ];
          # umbriel ships its own umbriel-portals.conf, which is used instead of the common config
          config =
            lib.genAttrs
              [
                "common"
                "umbriel"
              ]
              (_: {
                "org.freedesktop.impl.portal.FileChooser" = [
                  "luciole"
                  "gtk"
                ];
              });
        };
      };

      # custom scripts for the luciole context menu
      hj.xdg.data.files = {
        # ghostty rejects positional args
        "luciole/scripts/Open in Yazi".source = script "luciole-open-in-yazi" [ ] ''ghostty -e yazi "$1"'';
        "luciole/scripts/Bulk Rename".source = script "luciole-bulk-rename" [
          pkgs.renameutils
        ] ''ghostty -e qmv --format destination-only "$@"'';
      };

      custom.programs.noctalia.settings = {
        theme.templates.builtin_ids = [ "luciole" ];
      };
    };
}
