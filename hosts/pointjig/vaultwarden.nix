{ lib, config, ... }:
let
  inherit (config.sops) secrets;
  vaultwardenName = "vault.pointjig.de";
in
{
  sops = {
    defaultSopsFile = ./secrets.yaml;
    secrets.vaultwarden = { };
  };

  systemd.services.vaultwarden = {
    serviceConfig.StateDirectory = lib.mkForce "vaultwarden";
    after = [ "postgresql.target" ];
    requires = [ "postgresql.target" ];
  };

  services = {
    postgresql = {
      enable = true;
      ensureDatabases = [
        "vaultwarden"
      ];
      ensureUsers = [
        {
          name = "vaultwarden";
          ensureDBOwnership = true;
        }
      ];
    };
    nginx = {
      enable = lib.mkDefault true;
      virtualHosts."${vaultwardenName}" = {
        serverName = vaultwardenName;
        forceSSL = true;
        enableACME = true;
        http3 = true;
        kTLS = true;
        locations."/" = {
          proxyPass = "http://localhost:${toString config.services.vaultwarden.config.ROCKET_PORT}";
          extraConfig = ''
            if ($allowed_country = 0) {
              return 403;
            }
          '';
        };
      };
    };
    vaultwarden = {
      enable = true;
      dbBackend = "postgresql";
      environmentFile = secrets.vaultwarden.path;
      config = {
        DATABASE_URL = "postgresql:///vaultwarden?host=/run/postgresql";
        DOMAIN = "https://${vaultwardenName}";
        DATA_FOLDER = "/var/lib/vaultwarden";
        ENABLE_WEBSOCKET = true;
        LOG_LEVEL = "warn";
        PASSWORD_ITERATIONS = 600000;
        ROCKET_ADDRESS = "127.0.0.1";
        ROCKET_PORT = 8222;
        SIGNUPS_ALLOWED = false;
        TRASH_AUTO_DELETE_DAYS = 30;
        SMTP_HOST = "mail.pointjig.de";
        SMTP_FROM = "noreply@pointjig.de";
        SMTP_FROM_NAME = "Vaultwarden";
        SMTP_USERNAME = "postman";
        ICON_SERVICE = "internal";
      };
    };
  };
}
