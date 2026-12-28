{
  config,
  lib,
  user,
  ...
}:
{
  config = {
    services.openssh = {
      enable = true;
      # disable password auth
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
    };

    # keyring, oo7 provides the secret service instead of gnome-keyring
    services = {
      # prevent other modules from turning it back on
      gnome.gnome-keyring.enable = lib.mkForce false;
      oo7.enable = true;
    };

    security.pam.services = {
      login.oo7.enable = true;
      greetd.oo7.enable = true;
    };

    # autologin never sees a password, so oo7 decrypts the keyring with the sops secret,
    # read as is (a trailing newline would be part of the password)
    sops.secrets.keyring_password.owner = user;
    systemd.user.services.oo7-daemon.serviceConfig.LoadCredential =
      "oo7.keyring-encryption-password:${config.sops.secrets.keyring_password.path}";

    security = {
      sudo = {
        enable = true;
        extraConfig = ''
          Defaults passwd_tries=5
          Defaults lecture=never
        '';
      };
    };

    # Some programs need SUID wrappers, can be configured further or are
    # started in user sessions.
    environment.variables = {
      GNUPGHOME = "/home/${user}/.local/share/.gnupg";
    };

    programs.gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
    };
  };
}
