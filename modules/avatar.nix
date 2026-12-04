{
  tags = [ "gui" ];

  config =
    { user, ... }:
    {
      services.accounts-daemon.enable = true;

      # setup user avatar
      systemd.tmpfiles.settings = {
        "dots-user-avatar" = {
          "/var/lib/AccountsService/icons/${user}"."C" = {
            mode = "0644";
            user = "root";
            group = "root";
            argument = "${./avatar.png}";
          };

          "/var/lib/AccountsService/users/${user}"."f+" = {
            mode = "0600";
            user = "root";
            group = "root";
            argument = "[User]\nIcon=/var/lib/AccountsService/icons/${user}\n";
          };
        };
      };
    };
}
