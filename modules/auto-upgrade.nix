{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.custom-auto-upgrade;
in
{
  options.services.custom-auto-upgrade = {
    enable = lib.mkEnableOption "auto upgrade";

    url = lib.mkOption {
      type = lib.types.str;
      description = "URL of the git repo";
    };

    branch = lib.mkOption {
      type = lib.types.str;
      default = "main";
    };

    dates = lib.mkOption {
      type = lib.types.str;
      default = "04:00";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.custom-auto-upgrade = {
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      restartIfChanged = false;
      unitConfig = {
        X-StopOnRemoval = false;
        OnSuccess = "nix-gc.service";
      };
      path = with pkgs; [
        coreutils
        gitMinimal
        hostname
        nix
        systemd
      ];
      script = ''
        set -euo pipefail
        echo "Starting Auto-Upgrade..."
        TMP_DIR=$(mktemp -d -t nixos-upgrade-XXXXXX)
        clean_up() {
          echo "Cleaning up temporary directory..."
          rm -rf "$TMP_DIR"
        }
        trap clean_up EXIT

        echo "Cloning repository from ${cfg.url} (Branch: ${cfg.branch})..."
        git clone --depth 1 -b "${cfg.branch}" "${cfg.url}" "$TMP_DIR"

        cd "$TMP_DIR"
        echo "Building configuration..."
        nix-build . -A "$(hostname).config.system.build.toplevel"

        toplevel="$(readlink -f ./result)"

        echo "Sanity check, that a system configuration was built..."
        for file in bin/switch-to-configuration nixos-version init sw/bin; do
          if [ ! -e "$toplevel/$file" ]; then
            echo "System closure validation failed: missing $toplevel/$file" >&2
            exit 1
          fi
        done

        boot_configuration () {
          echo "Setting configuration via boot flag..."
          echo "Setting system profile..."
          nix-env --profile /nix/var/nix/profiles/system --set $toplevel
          "$toplevel/bin/switch-to-configuration" boot
          echo "Reboot required. Rebooting..."
          sleep 5
          reboot
        }

        activate_configuration() {
          echo "Setting configuration via switch flag..."
          status=0
          "$toplevel/bin/switch-to-configuration" test || status=$?
          # 100 means that init interface version has changed, it requires a reboot, all other exit != 0 codes indicate errors
          if [ "$status" -ne 0 ] && [ "$status" -ne 100 ]; then
            echo "Activation failed (exit $status). Not updating the boot default." >&2
            exit "$status"
          fi

          echo "Setting system profile..."
          nix-env --profile /nix/var/nix/profiles/system --set $toplevel
          "$toplevel/bin/switch-to-configuration" switch
        }


        echo "Checking if a reboot is required..."
        booted="$(readlink /run/booted-system/{initrd,kernel,kernel-modules})"
        built="$(readlink $toplevel/{initrd,kernel,kernel-modules})"

        echo "Activating configuration..."
        if [ "$booted" != "$built" ]; then
          boot_configuration
        else
          activate_configuration
        fi
      '';
    };

    # Timer, um den Service regelmäßig zu triggern
    systemd.timers.custom-auto-upgrade = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.dates;
        Persistent = true;
      };
    };
  };
}
