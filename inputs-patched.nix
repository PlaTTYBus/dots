args:
let
  # inputs from tack
  unpatchedInputs = (import ./.tack) {
    overrides = args.tackOverrides or { };
  };

  patcher = unpatchedInputs.nixpkgs.legacyPackages.x86_64-linux.callPackage ./patcher.nix { };
in
patcher.patch unpatchedInputs {
  nixpkgs = [
    ./patches/allow-unfree.patch
  ];
  wrappers = [
    # expose options used to build each wrapped package
    ./patches/nix-wrappers-expose-options.patch
  ];
}
