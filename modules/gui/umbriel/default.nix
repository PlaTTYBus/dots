{
  tags = [ "wm" ];

  config =
    {
      config,
      inputs,
      lib,
      pkgs,
      user,
      ...
    }:
    {
      options.custom = {
        programs.umbriel = {
          inherit (inputs.wrappers.wrappers.umbriel.wrapperOptions) settings;
        };
      };

      config = {
        # the nixpkgs module ships the portal from the same nixpkgs, so it matches the compositor version
        programs.umbriel = {
          enable = true;
          package = inputs.wrappers.wrappers.umbriel.wrap (
            wrapper:
            {
              inherit pkgs;
              package = pkgs.umbriel;
              settings =
                let
                  inherit (config.custom.programs.umbriel) settings;
                  # with Mod = Alt, explicit Alt binds collide with Mod binds and umbriel does not warn
                  normalize = key: lib.toLower (lib.replaceStrings [ "Mod+" ] [ "Alt+" ] key);
                  modChords =
                    settings.keybinds
                    |> lib.attrNames
                    |> lib.filter (lib.hasPrefix "Mod+")
                    |> map normalize;
                in
                if (settings.general.mod_key or null) == "Alt" then
                  settings
                  // {
                    keybinds = lib.filterAttrs (
                      key: _: lib.hasPrefix "Mod+" key || !(lib.elem (normalize key) modChords)
                    ) settings.keybinds;
                  }
                else
                  settings;

              includeOptional = [
                # use noctalia colors
                "/home/${user}/.config/umbriel/noctalia.toml"
                "/home/${user}/.config/umbriel/cursor.toml"
                # dynamic monitors on plug / unplug
                "/home/${user}/.config/umbriel/monitors.toml"
              ];

              # enableConfigValidation sets buildCommand.validateConfig.date instead of .data and fails to evaluate
              drv.installPhase = ''
                runHook preInstall
                ${lib.getExe wrapper.config.package} config validate -c ${wrapper.config.constructFiles.generatedConfig.path}
                runHook postInstall
              '';
            }
          );
        };

        xdg.portal = {
          config = {
            common.default = [ "gtk" ];
            umbriel."org.freedesktop.impl.portal.FileChooser" = "gtk";
          };

          extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
        };

        custom.programs = {
          # the builtin umbriel template runs a hook that edits ~/.config/umbriel/config.toml, which does not
          # exist with the nix config, a user template renders the same colors without the hook
          noctalia.user-templates = {
            umbriel = {
              input_path = "${pkgs.noctalia.src}/assets/templates/umbriel/umbriel.toml";
              output_path = "/home/${user}/.config/umbriel/noctalia.toml";
            };
          };

          print-config = {
            umbriel =
              let
                inherit (config.programs.umbriel.package.configuration.constructFiles) generatedConfig userConfig;
              in
              /* sh */ ''cat "${generatedConfig.outPath}" "${userConfig.outPath}" | moor --lang toml'';
          };
        };
      };
    };
}
