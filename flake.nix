{
  outputs =
    { self, ... }@args:
    let
      inputs = import ./inputs-patched.nix args;
      inherit (inputs.nixpkgs) lib;
      inherit (inputs.lamina.lib) mkHost mkPackages;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      # provide package for each system
      forAllSystems =
        f:
        lib.genAttrs systems (
          system:
          f (
            import inputs.nixpkgs {
              inherit system;
              config.allowUnfree = true;
            }
          )
        );

      mkHostInfo = tags: {
        inherit tags;
        inherit (lib) nixosSystem;
        modules = [ ./modules ];
        specialArgs = {
          inherit inputs self;
          lib = lib // {
            custom = import ./lib.nix { inherit lib; };
          };
          user = "pviel";
        };
        validTags = [
          "gui"
          "wm"
          "laptop"
          "vm"
          "cli"
        ];
      };

      # terminal only, see modules/hosts/cli
      # base holds the modules everything in modules/shell needs to evaluate
      mkCliHost =
        modules: cliBase:
        let
          info = mkHostInfo [ "cli" ];
        in
        mkHost "cli" (
          info
          // {
            modules = [
              ./modules/hosts/cli
              ./modules/hjem.nix
              ./modules/overlays.nix
              ./modules/sops.nix
            ]
            ++ modules;
            # the cli host only keeps what modules/shell adds to the base
            specialArgs = info.specialArgs // {
              inherit cliBase;
            };
          }
        );
      cliBase = mkCliHost [ ] null;

      hostInfo = {
        desktop = mkHostInfo [
          "gui"
          "wm"
        ];

        tuxedo = mkHostInfo [
          "gui"
          "wm"
          "laptop"
        ];

        qemu = mkHostInfo [
          "gui"
          "wm"
          "vm"
        ];
      };
    in
    {
      nixosConfigurations = {
        desktop = mkHost "desktop" hostInfo.desktop;
        tuxedo = mkHost "tuxedo" hostInfo.tuxedo;
        qemu = mkHost "qemu" hostInfo.qemu;
        cli = mkCliHost [ ./modules/shell ] cliBase.config;
      };

      devShells = forAllSystems (pkgs: {
        default = import ./devshell.nix { inherit pkgs; };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-rs);

      packages = forAllSystems (
        pkgs:
        mkPackages pkgs [ ./modules ] {
          inherit
            inputs
            self
            ;
          lib = lib // {
            custom = import ./lib.nix { inherit lib; };
          };
        }
        // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
          # everything modules/shell puts into environment.systemPackages, without the NixOS base system
          # install with: nix profile install github:PlaTTYBus/dots#cli
          cli =
            let
              basePaths = map (p: p.outPath) cliBase.config.environment.systemPackages;
              # only work on NixOS, nix itself comes from the distro
              nixosOnly = [
                "envfs"
                "ld-library-path"
                "nix"
                "nixos-option"
                "nixos-rebuild-ng"
              ];
            in
            pkgs.buildEnv {
              name = "dots-cli";
              paths = lib.filter (
                p: !(lib.elem p.outPath basePaths) && !(lib.elem (lib.getName p) nixosOnly)
              ) self.nixosConfigurations.cli.config.environment.systemPackages;
              extraOutputsToInstall = [ "man" ];
              ignoreCollisions = true;
            };
        }
      );
    };
}
