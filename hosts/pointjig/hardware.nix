{ modulesPath, pkgs, ... }:
let
  _1GB = 1024 * 1024 * 1024;
in
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    (modulesPath + "/profiles/minimal.nix")
  ];

  nixpkgs.hostPlatform.system = "x86_64-linux";

  boot = {
    kernelParams = [ "memhp_default_state=online" ];
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };
    zfs = {
      devNodes = "/dev/disk/by-partlabel";
      package = pkgs.zfs;
      forceImportRoot = false;
    };
    extraModprobeConfig = ''
      options zfs zfs_arc_max=${toString (2 * _1GB)}
    '';
  };
  hardware.facter.reportPath = ./facter.json;

}
