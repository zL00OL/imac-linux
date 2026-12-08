# The development VM: stock kernel, QEMU/SPICE integration, generated disk.
#
# This is the configuration that is actually booted and tested. It shares the
# desktop with the real machine but does not inherit imac.nix: the VM has no
# Apple 5K panel and no CS8409 codec, so the out-of-tree kernel work would only
# cost build time here.
{ config, pkgs, ... }:
{
  imports = [ ./configuration.nix ./vm-hardware.nix ];

  networking.hostName = "nixos-vm";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  services.qemuGuest.enable = true;
  services.spice-vdagentd.enable = true;

  # Convenience only; the real machine keeps a password on sudo.
  security.sudo.wheelNeedsPassword = false;
  users.users.ilya.initialPassword = "nixos";
  users.users.ilya.extraGroups = [ "libvirtd" ];
}
