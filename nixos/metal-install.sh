#!/usr/bin/env bash
# Install NixOS into a region of the internal disk, without touching macOS,
# the openSUSE root, the openSUSE ESP, or the XBOOTLDR staging partition.
#
# Two ways to select the region:
#
#   1. Free space (the default): uses the largest unallocated gap.
#        sudo nixos/metal-install.sh --dry-run
#
#   2. An existing, empty partition you created for NixOS (it is destroyed):
#        sudo REPLACE_PART=3 nixos/metal-install.sh --dry-run
#
# Either way the script only ever writes partitions inside the selected region
# and never formats or mounts an existing filesystem.
#
# Environment:
#   DISK=/dev/nvme0n1      target disk
#   REPO=/home/ilya/imac-linux
#   REPLACE_PART=          partition number to take over (empty = free space)
#   ESP_MIB=1024           size of the new NixOS ESP
#   MIN_ROOT_GIB=60        refuse to install into less than this
#
# The install itself reuses everything already in /nix/store, so an install
# after a prebuild copies instead of compiling.

set -euo pipefail

DISK=${DISK:-/dev/nvme0n1}
REPO=${REPO:-/home/ilya/imac-linux}
CONFIG=${CONFIG:-imac}
REPLACE_PART=${REPLACE_PART:-}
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
need efibootmgr
[ -b "$DISK" ] || die "not a block device: $DISK"

partdev() { case "$DISK" in *[0-9]) echo "${DISK}p$1" ;; *) echo "$DISK$1" ;; esac; }

mapfile -t rows < <(sgdisk -p "$DISK" | awk '
  /^ *[0-9]+ +[0-9]+ +[0-9]+/ { print $1, $2, $3 }')
[ "${#rows[@]}" -gt 0 ] || die "could not parse the partition table"

first_usable=$(sgdisk -p "$DISK" | sed -n 's/^First usable sector is \([0-9]*\).*/\1/p')
last_usable=$(sgdisk -p "$DISK" | sed -n 's/.*last usable sector is \([0-9]*\).*/\1/p')
[ -n "$first_usable" ] && [ -n "$last_usable" ] || die "could not read usable sector range"

mapfile -t sorted < <(printf '%s\n' "${rows[@]}" | sort -k2 -n)

# --- choose the region ------------------------------------------------------
if [ -n "$REPLACE_PART" ]; then
  row=$(printf '%s\n' "${rows[@]}" | awk -v n="$REPLACE_PART" '$1 == n')
  [ -n "$row" ] || die "partition $REPLACE_PART does not exist on $DISK"
  read -r _ region_start region_end <<<"$row"
  if findmnt -rn -S "$(partdev "$REPLACE_PART")" >/dev/null 2>&1; then
    die "partition $REPLACE_PART is mounted; unmount it first"
  fi
  # Absorb any free space directly after it, up to the next partition.
  next_start=$(printf '%s\n' "${sorted[@]}" | awk -v s="$region_start" '$2 > s { print $2; exit }')
  if [ -n "$next_start" ]; then
    region_end=$((next_start - 1))
  else
    region_end=$last_usable
  fi
  region_size=$((region_end - region_start + 1))
  raw=$(sgdisk -p "$DISK" | awk -v n="$REPLACE_PART" '$1 == n')
  say "replacing partition $REPLACE_PART:"
  say "  $raw"
  say "  the contents of $(partdev "$REPLACE_PART") will be destroyed"
else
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
  [ "$gap_size" -gt 0 ] || die "no free space and REPLACE_PART is not set"
  region_start=$gap_start
  region_end=$gap_end
  region_size=$gap_size
fi

region_mib=$((region_size / 2048))
say "disk:            $DISK"
say "region:          sectors $region_start..$region_end  (${region_mib} MiB)"

esp_sectors=$((ESP_MIB * 2048))
root_sectors=$((region_size - esp_sectors))
root_gib=$((root_sectors / 2097152))
[ "$root_sectors" -gt 0 ] || die "the region is smaller than the ESP (${ESP_MIB} MiB)"
[ "$root_gib" -ge "$MIN_ROOT_GIB" ] || \
  die "region gives only ${root_gib} GiB of root; need at least ${MIN_ROOT_GIB} GiB"

# Partition numbers, computed against the table as it will be after the
# optional delete. sgdisk assigns the lowest free number.
used_numbers=$(printf '%s\n' "${rows[@]}" | awk -v r="$REPLACE_PART" '$1 != r {print $1}' | sort -n)
lowest_free_except() {
  local skip=$1 n=1
  while :; do
    case " $(echo $used_numbers) " in *" $n "*) n=$((n + 1)); continue ;; esac
    [ "$n" = "$skip" ] || { echo "$n"; return; }
    n=$((n + 1))
  done
}
esp_new=$(lowest_free_except "")
root_new=$(lowest_free_except "$esp_new")

# 1 MiB alignment; APFS shrink leaves an arbitrary end sector.
align() { echo $(( (($1) + 2047) / 2048 * 2048 )); }
esp_start=$(align "$region_start")
esp_end=$((esp_start + esp_sectors - 1))
root_start=$(align "$((esp_end + 1))")
root_end=$region_end
[ "$esp_end" -lt "$root_start" ] && [ "$root_start" -le "$root_end" ] || \
  die "region too small after alignment"

say ""
say "plan:"
if [ -n "$REPLACE_PART" ]; then
  say "  delete partition ${REPLACE_PART}"
fi
say "  $(partdev "$esp_new")  ${ESP_MIB} MiB   FAT32 ESP          sectors $esp_start..$esp_end"
say "  $(partdev "$root_new")  ${root_gib} GiB   btrfs root         sectors $root_start..$root_end"
say "  untouched: macOS, the openSUSE root and ESP, and the XBOOTLDR partition"
say ""

if [ "$DRY" = 1 ]; then
  say "dry run: nothing was changed."
  exit 0
fi
[ "$YES" = 1 ] || die "refusing to partition without --yes (run --dry-run first)"

# --- partition --------------------------------------------------------------
if [ -n "$REPLACE_PART" ]; then
  sgdisk --delete="$REPLACE_PART" "$DISK"
fi
sgdisk --new="${esp_new}:${esp_start}:${esp_end}" \
       --typecode="${esp_new}:EF00" \
       --change-name="${esp_new}:NIXOS ESP" "$DISK"
sgdisk --new="${root_new}:${root_start}:${root_end}" \
       --typecode="${root_new}:8300" \
       --change-name="${root_new}:nixos-root" "$DISK"
partprobe "$DISK"
udevadm settle

ESP_DEV=$(partdev "$esp_new")
ROOT_DEV=$(partdev "$root_new")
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

# Reuse the password this machine already uses. The hash is copied from the
# running system; no secret is written to the repository.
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
  say "  (if Apple firmware ignores BootNext: hold Option, pick NIXOSESP)"
  say ""
  say "After NixOS proves itself, make it permanent with:"
  say "  sudo efibootmgr -o $new_entry,$boot_order_before"
else
  say "warning: no 'Linux Boot Manager' entry found; check efibootmgr -v"
fi
