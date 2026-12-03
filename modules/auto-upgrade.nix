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

        echo "Validating system closure..."
        for file in bin/switch-to-configuration nixos-version init sw/bin; do
          if [ ! -e "$toplevel/$file" ]; then
            echo "System closure validation failed: missing $toplevel/$file" >&2
            exit 1
          fi
        done

        run_switch_to_configuration() {
          systemd-run \
            --unit=nixos-rebuild-switch-to-configuration \
            --collect \
            --no-ask-password \
            --quiet \
            --service-type=exec \
            --wait \
            --verbose \
            --output=cat \
            "$@"
        }

        echo "Activating configuration..."
        status=0
        run_switch_to_configuration "$toplevel/bin/switch-to-configuration" test || status=$?

        # 100 means the new configuration only takes effect after a reboot.
        if [ "$status" -ne 0 ] && [ "$status" -ne 100 ]; then
          echo "Activation failed (exit $status). Not updating the boot default." >&2
          exit "$status"
        fi

        echo "Setting system profile..."
        nix-env --profile /nix/var/nix/profiles/system --set $toplevel

        echo "Adding configuration to the bootloader..."
        run_switch_to_configuration "$toplevel/bin/switch-to-configuration" boot

        echo "Checking if a reboot is required..."
        booted="$(readlink /run/booted-system/{initrd,kernel,kernel-modules})"
        built="$toplevel/{initrd,kernel,kernel-modules})"

        if [ "$status" -eq 100 ] || [ "$booted" != "$built" ]; then
          echo "Reboot required. Rebooting..."
          sleep 5
          reboot
        else
          echo "No reboot required. Upgrade complete."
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
