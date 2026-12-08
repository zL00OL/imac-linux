#!/usr/bin/env bash
# Partition the development VM's blank disk and generate its hardware config.
# Run inside the NixOS live ISO, with the repo shared at /repo.
set -euo pipefail

DISK=/dev/vda

echo "== wiping $DISK =="
wipefs -a "$DISK"
parted -s "$DISK" -- mklabel gpt
parted -s "$DISK" -- mkpart ESP fat32 1MiB 512MiB
parted -s "$DISK" -- set 1 esp on
parted -s "$DISK" -- mkpart primary ext4 512MiB 100%
sleep 2
partprobe "$DISK" || true
sleep 1

echo "== formatting =="
mkfs.fat -F 32 -n BOOT "${DISK}1"
mkfs.ext4 -F -L nixos "${DISK}2"

echo "== mounting =="
mount "${DISK}2" /mnt
mkdir -p /mnt/boot
mount "${DISK}1" /mnt/boot

echo "== generating hardware config =="
nixos-generate-config --root /mnt
cp /mnt/etc/nixos/hardware-configuration.nix /repo/nixos/vm-hardware.nix
sync

echo "OK: installed target mounted at /mnt, hardware config copied to the repo"
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS
