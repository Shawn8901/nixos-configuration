{
  config,
  pkgs,
  lib,
  ...
}:
let
  haName = "ha.pointjig.de";
  haPort = 8123;
in
{
  sops.secrets = {
    hass-token = { };
    lego-dode = { };
  };
  networking.firewall = {
    allowedTCPPorts = [
      8080
      8443
    ];
    allowedUDPPorts = [
      8443
    ];
  };

  services = {
    home-assistant = {
      enable = true;
      extraComponents = [
        "androidtv_remote"
        "roomba"
        "matter"
        "otbr"
        "thread"
        "tplink_tapo"
        "picnic"
        "fritzbox"
        "prometheus"
      ];
      config = {
        recorder.db_url = "postgresql://@/hass";
        "automation ui" = "!include automations.yaml";
        "scene ui" = "!include scenes.yaml";
        "script ui" = "!include scripts.yaml";
        prometheus = {
          namespace = "hass";
        };
        homeassistant.time_zone = null;
        mobile_app = { };
        rest = [
          {
            resource = "https://www.heizoel24.de/DailyPriceXml.ashx?zipCode=47239&litre=2000&unloadingpoints=1";
            headers = {
              user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:124.0) Gecko/20100101 Firefox/124.0";
            };
            scan_interval = 7200;
            sensor = [
              {
                name = "heizoelpreis";
                value_template = "{{ value_json['result']['deliveries']['delivery']['price'][0]['#text'] | regex_replace(find=',' , replace='.') | float }}";
                unit_of_measurement = "EUR";
                state_class = "total";
                device_class = "monetary";
                unique_id = "heizoelpreis";
              }
            ];
          }
        ];
      };
      extraPackages =
        python3Packages: with python3Packages; [
          gtts
          pychromecast
          psycopg2
        ];
      customLovelaceModules = with pkgs.home-assistant-custom-lovelace-modules; [
        xiaomi-vacuum-map-card
        apexcharts-card
      ];
      customComponents = with pkgs.home-assistant-custom-components; [
        better_thermostat
        dwd
        hochwasserportal
        # spook

        (pkgs.buildHomeAssistantComponent {
          owner = "Sdahl1234";
          domain = "intex_wa510";
          version = "0.6.3-unstable-2026-06-22";

          src = pkgs.fetchFromGitHub {
            owner = "Sdahl1234";
            repo = "intex_wa510";
            rev = "d2b4efdd5ecf6d9b5c29a2212aed4cb41f0b35a8";
            hash = "sha256-VCNUrHdF6eLl2iJ8iodOkFJM1J1x2IlFZAjQTm1kc0k=";
          };
        })
      ];
    };
    matterjs-server.enable = true;
    openthread-border-router = {
      enable = true;
      openFirewall = true;
      backboneInterfaces = [ "enp0s31f6" ];
      radio = {
        device = "/dev/serial/by-id/usb-Nabu_Casa_ZBT-2_441BF685FD94-if00";
        baudRate = 460800;
        flowControl = true;
      };
      rest = {
        listenAddress = "0.0.0.0";
        listenPort = 8081;
      };
      web = {
        enable = true;
        listenAddress = "0.0.0.0";
      };
    };
    avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };
    vmagent.prometheusConfig.scrape_configs = [
      {
        job_name = "hass";
        static_configs = [
          {
            targets = [ "127.0.0.1:${toString haPort}" ];
          }
        ];
        scrape_interval = "5s";
        metrics_path = "/api/prometheus";
        bearer_token_file = "/run/credentials/vmagent.service/hass_token";
      }
    ];
    nginx = {
      enable = lib.mkDefault true;
      recommendedGzipSettings = true;
      recommendedOptimisation = true;
      recommendedTlsSettings = true;
      recommendedProxySettings = true;
      defaultHTTPListenPort = 8080;
      defaultSSLListenPort = 8443;
      virtualHosts."${haName}" = {
        serverName = haName;
        forceSSL = true;
        useACMEHost = haName;
        kTLS = true;
        extraConfig = ''
          proxy_buffering off;
        '';
        locations = {
          "/" = {
            proxyPass = "http://127.0.0.1:${toString haPort}";
            recommendedProxySettings = true;
            proxyWebsockets = true;
            extraConfig = ''
              if ($allowed_country = 0) {
                return 403;
              }
            '';
          };
        };
      };
    };
    postgresql = {
      enable = lib.mkDefault true;
      ensureDatabases = [ "hass" ];
      ensureUsers = [
        {
          name = "hass";
          ensureDBOwnership = true;
        }
      ];
    };
  };
  systemd.services.vmagent.serviceConfig.LoadCredential =
    "hass_token:${config.sops.secrets.hass-token.path}";
  users.users.hass.extraGroups = [ "dialout" ];

  security.acme = {
    acceptTerms = true;
    certs."${haName}" = {
      dnsProvider = "dode";
      credentialFiles.DODE_TOKEN_FILE = config.sops.secrets.lego-dode.path;
      group = "nginx";
      dnsResolver = "ns1.domainoffensive.de";
    };
  };
}
