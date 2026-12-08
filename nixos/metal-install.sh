#!/usr/bin/env bash
# Install NixOS into unallocated space on the internal disk, without touching
# the openSUSE partitions, the openSUSE ESP, or macOS.
#
# Intended flow:
#   1. In macOS, Disk Utility -> APFS container -> resize, leaving free space.
#      (Shrinking APFS from Linux is not safe; this script refuses to.)
#   2. Boot back into openSUSE and run this script with --dry-run.
#   3. Run it for real. It only ever creates partitions inside the free gap.
#   4. openSUSE stays the default boot entry. Boot NixOS once with the
#      efibootmgr -n line the script prints.
#
# Usage:
#   sudo nixos/metal-install.sh --dry-run
#   sudo nixos/metal-install.sh --yes
#
# Environment:
#   DISK=/dev/nvme0n1      target disk
#   REPO=/home/ilya/imac-linux
#   ESP_MIB=1024           size of the new NixOS ESP
#   MIN_ROOT_GIB=60        refuse to install into less than this
#
# This script never formats, mounts or deletes an existing partition. The only
# sgdisk operations it performs are --new inside the free gap and --typecode on
# the partitions it just created.

set -euo pipefail

DISK=${DISK:-/dev/nvme0n1}
REPO=${REPO:-/home/ilya/imac-linux}
CONFIG=${CONFIG:-imac}
ESP_MIB=${ESP_MIB:-1024}
MIN_ROOT_GIB=${MIN_ROOT_GIB:-60}
MNT=${MNT:-/mnt}

YES=0
DRY=0
for arg in "$@"; do
  case "$arg" in
    --yes|-y) YES=1 ;;
    --dry-run|-n) DRY=1 ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed 's/^# \?//; $d'; exit 0 ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

say()  { printf '%s\n' "$*"; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }

[ "$(id -u)" = 0 ] || die "run as root"
need sgdisk
need partprobe
need mkfs.vfat
need mkfs.btrfs
need btrfs
need blkid
need efibootmgr
[ -b "$DISK" ] || die "not a block device: $DISK"

# --- refuse to touch a disk we are running from in a way that matters -------
if findmnt -rn -S "${DISK}p1" >/dev/null 2>&1; then
  say "note: ${DISK}p1 (the openSUSE ESP) is mounted; it will not be modified."
fi

# --- find the largest free gap in the partition table -----------------------
# sgdisk -p lines look like:
#   Number  Start (sector)    End (sector)  Size       Code  Name
#      1              40          409639   200.0 MiB   EF00  EFI System Partition
mapfile -t rows < <(sgdisk -p "$DISK" | awk '
  /^ *[0-9]+ +[0-9]+ +[0-9]+/ { print $1, $2, $3 }')
[ "${#rows[@]}" -gt 0 ] || die "could not parse the partition table"

first_usable=$(sgdisk -p "$DISK" | sed -n 's/^First usable sector is \([0-9]*\).*/\1/p')
last_usable=$(sgdisk -p "$DISK" | sed -n 's/.*last usable sector is \([0-9]*\).*/\1/p')
[ -n "$first_usable" ] && [ -n "$last_usable" ] || die "could not read usable sector range"

# Build a sorted list of occupied ranges and walk the gaps.
mapfile -t sorted < <(printf '%s\n' "${rows[@]}" | sort -k2 -n)
gap_start=""
gap_end=""
gap_size=0
cursor=$first_usable
for row in "${sorted[@]}"; do
  read -r _num start end <<<"$row"
  if [ "$start" -gt "$cursor" ]; then
    size=$((start - cursor))
    if [ "$size" -gt "$gap_size" ]; then
      gap_size=$size; gap_start=$cursor; gap_end=$((start - 1))
    fi
  fi
  [ "$end" -ge "$cursor" ] && cursor=$((end + 1))
done
if [ "$last_usable" -ge "$cursor" ]; then
  size=$((last_usable - cursor + 1))
  if [ "$size" -gt "$gap_size" ]; then
    gap_size=$size; gap_start=$cursor; gap_end=$last_usable
  fi
fi

gap_mib=$((gap_size / 2048))
say "disk:            $DISK"
say "free gap:        sectors $gap_start..$gap_end  (${gap_mib} MiB)"
[ "$gap_size" -gt 0 ] || die "no free space. Shrink the APFS container in macOS Disk Utility first."

esp_sectors=$((ESP_MIB * 2048))
root_sectors=$((gap_size - esp_sectors))
root_gib=$((root_sectors / 2097152))
[ "$root_sectors" -gt 0 ] || die "the free gap is smaller than the ESP (${ESP_MIB} MiB)"
[ "$root_gib" -ge "$MIN_ROOT_GIB" ] || \
  die "free space gives only ${root_gib} GiB of root; need at least ${MIN_ROOT_GIB} GiB"

# New partition numbers: sgdisk assigns the lowest free number.
esp_new=$(sgdisk -p "$DISK" | awk '
  /^ *[0-9]+ +[0-9]+ +[0-9]+/ {used[$1]=1}
  END { for (i = 1; i <= 128; i++) if (!used[i]) { print i; exit } }')
root_new=$((esp_new + 1))
while sgdisk -p "$DISK" | awk -v n="$root_new" '$1 == n {found=1} END {exit !found}'; do
  root_new=$((root_new + 1))
done

# 1 MiB alignment; APFS shrink leaves an arbitrary end sector.
align() { echo $(( (($1) + 2047) / 2048 * 2048 )); }
esp_start=$(align "$gap_start")
esp_end=$((esp_start + esp_sectors - 1))
root_start=$(align "$((esp_end + 1))")
root_end=$gap_end
[ "$esp_end" -lt "$root_start" ] && [ "$root_start" -le "$root_end" ] || \
  die "free gap too small after alignment"

say ""
say "plan:"
say "  ${DISK}p${esp_new}  ${ESP_MIB} MiB   FAT32, ESP          sectors $esp_start..$esp_end"
say "  ${DISK}p${root_new}  ${root_gib} GiB   btrfs (NixOS root)  sectors $root_start..$root_end"
say "  untouched: every existing partition, including the openSUSE ESP and macOS"
say ""

if [ "$DRY" = 1 ]; then
  say "dry run: nothing was changed."
  exit 0
fi
if [ "$YES" != 1 ]; then
  die "refusing to partition without --yes (run --dry-run first)"
fi

# --- partition --------------------------------------------------------------
sgdisk --new="${esp_new}:${esp_start}:${esp_end}" \
       --typecode="${esp_new}:EF00" \
       --change-name="${esp_new}:NIXOS ESP" "$DISK"
sgdisk --new="${root_new}:${root_start}:${root_end}" \
       --typecode="${root_new}:8300" \
       --change-name="${root_new}:nixos-root" "$DISK"
partprobe "$DISK"
udevadm settle

case "$DISK" in
  *[0-9]) ESP_DEV="${DISK}p${esp_new}"; ROOT_DEV="${DISK}p${root_new}" ;;
  *)      ESP_DEV="${DISK}${esp_new}";  ROOT_DEV="${DISK}${root_new}" ;;
esac
[ -b "$ESP_DEV" ]  || die "missing $ESP_DEV after partitioning"
[ -b "$ROOT_DEV" ] || die "missing $ROOT_DEV after partitioning"

# --- filesystems ------------------------------------------------------------
umount -R "$MNT" 2>/dev/null || true
mkfs.vfat -F 32 -n NIXOSESP "$ESP_DEV"
mkfs.btrfs -f -L nixos "$ROOT_DEV"

mount "$ROOT_DEV" "$MNT"
btrfs subvolume create "$MNT/@" "$MNT/@home" "$MNT/@nix"
umount "$MNT"
mount -o subvol=@,noatime,compress=zstd:3 "$ROOT_DEV" "$MNT"
mkdir -p "$MNT/home" "$MNT/nix" "$MNT/boot"
mount -o subvol=@home,noatime,compress=zstd:3 "$ROOT_DEV" "$MNT/home"
mount -o subvol=@nix,noatime,compress=zstd:3 "$ROOT_DEV" "$MNT/nix"
mount "$ESP_DEV" "$MNT/boot"

# --- hardware config, generated from the running machine --------------------
say ""
say "-- generating hardware configuration --"
TOOLS=$(nix build --no-link --print-out-paths "$REPO#install-tools")
export PATH="$TOOLS/bin:$PATH"
nixos-generate-config --root "$MNT"
cp "$MNT/etc/nixos/hardware-configuration.nix" "$REPO/nixos/hardware-imac.nix"
chown ilya:users "$REPO/nixos/hardware-imac.nix"
grep -q 'fileSystems."/"' "$REPO/nixos/hardware-imac.nix" || die "generated hardware config has no root filesystem"

# --- install ----------------------------------------------------------------
say ""
say "-- nixos-install (# $CONFIG) --"
boot_order_before=$(efibootmgr | sed -n 's/^BootOrder: //p')

nixos-install --root "$MNT" --flake "$REPO#$CONFIG" --no-root-passwd

# Give the new user the same password this machine already uses. The hash is
# copied from the running system; no secret is written to the repository.
hash=$(getent shadow ilya | cut -d: -f2)
if [ -n "$hash" ] && [ "${hash:0:1}" != "!" ]; then
  python3 - "$MNT/etc/shadow" "$hash" <<'PY'
import sys
path, h = sys.argv[1], sys.argv[2]
lines = open(path).read().splitlines()
out = []
for line in lines:
    f = line.split(':')
    if f and f[0] == 'ilya':
        f[1] = h
        line = ':'.join(f)
    out.append(line)
open(path, 'w').write('\n'.join(out) + '\n')
PY
  say "set ilya's password to the one this openSUSE account uses"
else
  say "warning: could not copy a password hash; set one with:"
  say "  nixos-enter --root $MNT -c 'passwd ilya'"
fi

# --- keep openSUSE as the default boot entry -------------------------------
boot_order_after=$(efibootmgr | sed -n 's/^BootOrder: //p')
new_entry=$(efibootmgr | sed -n 's/^Boot\([0-9A-F]\{4\}\)\* Linux Boot Manager.*/\1/p' | head -n 1)
if [ -n "$new_entry" ]; then
  ordered="$boot_order_before"
  case ",$ordered," in *,${new_entry},*) ;; *) ordered="${ordered:+$ordered,}${new_entry}" ;; esac
  efibootmgr -o "$ordered" >/dev/null
fi

umount -R "$MNT"

say ""
say "installed."
say ""
if [ -n "$new_entry" ]; then
  say "openSUSE is still the default. To boot NixOS once:"
  say "  sudo efibootmgr -n $new_entry && sudo reboot"
  say ""
  say "After NixOS proves itself, make it permanent with:"
  say "  sudo efibootmgr -o $new_entry,$boot_order_before"
else
  say "warning: no 'Linux Boot Manager' entry found; check efibootmgr -v"
fi
