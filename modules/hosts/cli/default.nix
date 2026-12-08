# terminal only host for machines that are not NixOS (wsl, kali, ...)
# only modules/shell is evaluated, see flake.nix, the system itself is never installed:
# install.sh installs the cli apps into the user profile from packages.<system>.cli
{
  hosts = [ "cli" ];

  config =
    {
      cliBase,
      config,
      lib,
      options,
      pkgs,
      user,
      ...
    }:
    let
      # the user on wsl / kali is not necessarily the flake user
      toHome = lib.replaceStrings [ "/home/${user}" ] [ "$HOME" ];

      # double quotes only where $HOME has to be expanded by fish
      toFishValue =
        s:
        let
          s' = toHome s;
        in
        if s' == s then lib.escapeShellArg s else ''"${lib.escape [ ''"'' "\\" ] s'}"'';

      # only what modules/shell adds on top of the NixOS base, which is missing on other distros anyway
      notInBase = base: lib.filterAttrs (name: v: (base.${name} or null) != v);

      # nix-ld and the desktop only exist on NixOS
      ignoredVariables = [
        "NIX_LD"
        "NIX_LD_LIBRARY_PATH"
        "NIXPKGS_CONFIG"
        "TERMINAL"
        # sh syntax, tmux falls back to /tmp
        "TMUX_TMPDIR"
        "XCOMPOSECACHE"
        "XDG_CACHE_HOME"
        "XDG_CONFIG_HOME"
        "XDG_DATA_HOME"
        "XDG_STATE_HOME"
      ];

      # /etc/direnv with the nix-direnv setup, as a store path
      direnvConfig =
        config.environment.etc
        |> lib.filterAttrs (name: _: lib.hasPrefix "direnv/" name)
        |> lib.mapAttrsToList (
          name: file: {
            name = lib.removePrefix "direnv/" name;
            path = file.source;
          }
        )
        |> pkgs.linkFarm "direnv-config";

      variables =
        lib.removeAttrs config.environment.variables ignoredVariables
        |> notInBase cliBase.environment.variables
        |> lib.filterAttrs (_: v: lib.isString v || lib.isInt v)
        |> (vars: vars // { DIRENV_CONFIG = "${direnvConfig}"; })
        |> lib.mapAttrsToList (name: v: "set -gx ${name} ${toFishValue (toString v)}")
        |> lib.concatLines;

      # single quotes, $HOME in an abbr is expanded when the command runs
      abbrs =
        config.programs.fish.shellAbbrs
        |> notInBase cliBase.environment.shellAliases
        |> lib.filterAttrs (_: lib.isString)
        |> lib.mapAttrsToList (
          name: v: "abbr --add -- ${lib.escapeShellArg name} ${lib.escapeShellArg (toHome v)}"
        )
        |> lib.concatLines;

      # the init of the fish module itself only sets up /etc/fish
      interactiveShellInit =
        options.programs.fish.interactiveShellInit.definitionsWithLocations
        |> lib.filter (def: !(lib.hasSuffix "nixos/modules/programs/fish.nix" def.file))
        |> map (def: def.value.content or def.value)
        |> lib.concatLines;

      # NixOS sets up the shell of modules/shell in /etc/fish, add it to the fish config instead
      fish = pkgs.custom.fish.wrap {
        configFile.content = lib.mkAfter /* fish */ ''
          ${variables}
          if status is-interactive
          ${abbrs}
          ${interactiveShellInit}
          end
        '';
      };
    in
    {
      # stubs so the configuration evaluates
      boot.loader.grub.enable = false;
      fileSystems."/" = {
        device = "none";
        fsType = "tmpfs";
      };
      users.users.${user} = {
        isNormalUser = true;
        # the login shell is added to systemPackages as well
        shell = lib.mkIf (cliBase != null) (lib.mkForce fish);
      };
      system.stateVersion = "26.05";

      programs.fish.package = lib.mkIf (cliBase != null) (lib.mkForce fish);

      # the starship symbols need a nerd font in the terminal, fonts.nix is NixOS only
      # install.sh links the fonts of the nix profile to where fontconfig of the distro finds them
      environment.systemPackages = lib.mkIf (cliBase != null) [ pkgs.nerd-fonts.jetbrains-mono ];
    };
}
