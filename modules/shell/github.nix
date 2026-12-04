{
  config,
  inputs,
  lib,
  pkgs,
  user,
  ...
}:
let
  secret = config.sops.secrets.github_token;

  # wrap gh to set GITHUB_TOKEN
  gh = inputs.wrappers.lib.wrapPackage {
    inherit pkgs;
    package = pkgs.gh;
    env.GH_CONFIG_DIR = pkgs.writeTextDir "/config.yml" (lib.strings.toJSON { version = 1; });
    runShell = [
      # sops-nix only decrypts the secret on NixOS, on the cli host it is decrypted with the
      # age key in ~/.config/sops/age/keys.txt (see install.sh)
      /* sh */ ''
        if [ -r "${secret.path}" ]; then
          GITHUB_TOKEN=$(cat "${secret.path}")
          export GITHUB_TOKEN
        elif [ -z "''${GITHUB_TOKEN:-}" ]; then
          if token=$(${lib.getExe pkgs.sops} --decrypt --extract '["${secret.key}"]' "${secret.sopsFile}" 2>/dev/null); then
            GITHUB_TOKEN=$token
            export GITHUB_TOKEN
          fi
          unset token
        fi
      ''
    ];
  };
in
{
  # setup auth token for gh
  sops.secrets.github_token.owner = user;


  # needed for github authentication for private repos
  # adapted from home-manager:
  # https://github.com/nix-community/home-manager/blob/142acd7a7d9eb7f0bb647f053b4ddfd01fdfbf1d/modules/programs/gh.nix#L191
  programs.git.config = {
    # use https with the token above for all github remotes, so the passphrase protected ssh key is never needed
    url."https://github.com/".insteadOf = [
      "git@github.com:"
      "ssh://git@github.com/"
    ];

    credential =
      [
        "https://github.com"
        "https://gist.github.com"
      ]
      |> map (
        host:
        lib.nameValuePair host {
          helper = [
            ""
            "${lib.getExe gh} auth git-credential"
          ];
        }
      )
      |> lib.listToAttrs;
  };

  environment.systemPackages = [ gh ];
}
