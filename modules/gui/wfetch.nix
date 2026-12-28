{
  tags = [ "wm" ];

  config =
    { inputs, system, ... }:
    {
      environment.systemPackages = [
        inputs.wfetch.packages.${system}.default
      ];

      custom.programs = {
        noctalia.user-templates = {
          wfetch = {
            post_hook = "bash -c 'pgrep -f .wfetch-wrapped >/dev/null && pkill -SIGUSR2 .wfetch-wrapped || true'";
          };
        };
      };
    };
}
