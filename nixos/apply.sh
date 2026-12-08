#!/usr/bin/env bash
# Build a NixOS configuration from a guest-local copy of this repository.
#
# Why a copy: the repo is shared into the VM over 9p, and Nix may write
# flake.lock into the flake directory while it hashes that same directory.
# Hashing and then copying makes the NAR hash disagree. Copying first keeps
# the input stable.
#
# Run inside the NixOS guest, with the repo mounted at /repo:
#
#   sudo /repo/nixos/apply.sh install    # first install, target root at /mnt
#   sudo /repo/nixos/apply.sh switch     # rebuild the running system
#   sudo /repo/nixos/apply.sh build      # build without switching
#
# The configuration defaults to `vm`; override with CONFIG=imac.
set -euo pipefail

SRC=${SRC:-/repo}
DEST=${DEST:-/var/tmp/imac-repo}
CONFIG=${CONFIG:-vm}

rm -rf "$DEST"
mkdir -p "$DEST"
# Copy what the flake needs, not the whole repository history.
cp -a "$SRC/flake.nix" "$SRC/nixos" "$DEST/"
[ -f "$SRC/flake.lock" ] && cp -a "$SRC/flake.lock" "$DEST/"
if [ "$CONFIG" = imac ]; then
  cp -a "$SRC/patches" "$SRC/firmware" "$SRC/wireplumber" "$SRC/home" "$DEST/"
fi

case "${1:-switch}" in
  install)
    nixos-install --root /mnt --flake "path:$DEST#$CONFIG" --no-root-passwd
    ;;
  switch)
    nixos-rebuild switch --flake "path:$DEST#$CONFIG"
    ;;
  build)
    nix build "path:$DEST#nixosConfigurations.$CONFIG.config.system.build.toplevel" \
      --print-out-paths
    ;;
  *)
    echo "usage: $0 install|switch|build" >&2
    exit 2
    ;;
esac
