# GENERATED FILE — replace this with the output of `nixos-generate-config`.
#
# It is a placeholder so that `nix flake check` and `nix eval` can see the
# `imac` configuration before NixOS has ever been installed on the machine.
# The device labels below are guesses; the real file must carry the UUIDs of
# the disks NixOS is actually installed on.
#
# Before installing, read docs/boot-layout.md. The reference machine's ESP (p1)
# has ~100 MiB free, which is not enough for a NixOS kernel pair, and the
# openSUSE entry on it must survive. That is why this repository recommends
# either an external SSD with its own ESP, or a deliberate repartition — not
# installing over the existing ESP.
#
# On the target system:
#
#   nixos-generate-config --root /mnt
#   cp /mnt/etc/nixos/hardware-configuration.nix nixos/hardware-imac.nix
#
{ lib, ... }:
{
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/NIXOS-BOOT";
    fsType = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };

  swapDevices = [ ];
}
