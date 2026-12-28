{
  pkgs,
  config,
  lib,
  ...
}:
{
  options.includes.server.enable = lib.mkEnableOption "Enable server configurations";

  config = lib.mkIf (config.includes.server.enable) {

    sops.secrets.maxmind.sopsFile = ./secrets.yaml;

    environment.systemPackages = [
      pkgs.gitMinimal
      pkgs.btop
    ];

    networking = {
      firewall.logRefusedConnections = lib.mkDefault true;
      networkmanager.enable = false;
      nftables.enable = true;
      dhcpcd.enable = lib.mkDefault false;
      useNetworkd = lib.mkDefault true;
    };
    hardware = {
      bluetooth.enable = lib.mkDefault false;
      graphics.enable = false;
    };
    security.acme = {
      acceptTerms = true;
      defaults.email = lib.mkDefault "shawn@pointjig.de";
    };
    services = {
      logrotate.enable = true;
      qemuGuest.enable = true;
      resolved = {
        enable = lib.mkDefault true;
        settings.Resolve.LLMNR = "false";
      };
      vnstat.enable = true;
      openssh = {
        enable = true;
        ports = [ 2242 ];
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
      };
      fail2ban = {
        enable = true;
        maxretry = 3;
        bantime = "24h";
        bantime-increment.enable = true;
      };
      custom-auto-upgrade = {
        enable = true;
        url = "https://github.com/shawn8901/nixos-configuration";
        dates = "04:00";
      };
      geoipupdate = {
        enable = config.services.nginx.enable;
        settings = {
          AccountID = 1181822;
          EditionIDs = [ "GeoLite2-Country" ];
          LicenseKey = config.sops.secrets.maxmind.path;
        };
      };
      nginx = {
        additionalModules = with pkgs.nginxModules; [ geoip2 ];
        appendHttpConfig = ''
          geoip2 ${config.services.geoipupdate.settings.DatabaseDirectory}/GeoLite2-Country.mmdb {
            auto_reload 120m;
            $geoip2_country_code country iso_code;
          }
          map $geoip2_country_code $allowed_country {
            default 0;
            ${lib.concatStringsSep "\n  " (map (c: "${c} 1;") [ "DE" ])}
          }
        '';
      };
    };
  };
}
