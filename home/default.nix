# Home Manager: the per-user desktop from the reference machine.
#
# These files are seeded rather than symlinked. KDE rewrites its rc files
# constantly (KConfig saves by rename), so a read-only symlink into /nix/store
# would either break saving or be replaced on first write and restored on the
# next rebuild, silently discarding the user's changes. Seeding copies a file
# only when it does not exist yet; after that it belongs to the user.
#
# Re-apply the flake's copies deliberately with:
#   imac-reseed-dotfiles --force
{ pkgs, lib, ... }:

let
  src = ./.;

  # Whole trees copied into the home directory, keeping relative paths.
  dirMap = [
    { from = "config"; to = ".config"; }
    { from = "local/share/konsole"; to = ".local/share/konsole"; }
    { from = "local/share/kwin/scripts/krohnkite"; to = ".local/share/kwin/scripts/krohnkite"; }
    { from = "local/share/color-schemes"; to = ".local/share/color-schemes"; }
    { from = "autostart"; to = ".config/autostart"; }
  ];

  # Single files.
  fileMap = [
    { from = "stellarium/config.ini"; to = ".stellarium/config.ini"; }
  ];

  seedDirs = lib.concatMapStrings ({ from, to }: ''
    if [ -d "${src}/${from}" ]; then
      mkdir -p "$HOME/${to}"
      cp -r --no-clobber "${src}/${from}/." "$HOME/${to}/" || true
    fi
  '') dirMap;

  seedFiles = lib.concatMapStrings ({ from, to }: ''
    if [ ! -e "$HOME/${to}" ]; then
      mkdir -p "$HOME/$(dirname "${to}")"
      cp -p "${src}/${from}" "$HOME/${to}"
    fi
  '') fileMap;

  reseed = pkgs.writeShellScriptBin "imac-reseed-dotfiles" ''
    set -eu
    if [ "''${1:-}" != "--force" ]; then
      echo "usage: imac-reseed-dotfiles --force" >&2
      echo "Replaces the seeded ~/.config files (KDE, Konsole, OpenCode)" >&2
      echo "and Stellarium's config with the flake's copies." >&2
      exit 2
    fi
    backup="$HOME/.imac-dotfiles-backup-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$backup"
    ${lib.concatMapStrings ({ from, to }: ''
      if [ -e "$HOME/${to}" ]; then
        mkdir -p "$backup/$(dirname "${to}")"
        cp -a "$HOME/${to}" "$backup/${to}" 2>/dev/null || true
      fi
      mkdir -p "$HOME/${to}"
      cp -a "${src}/${from}/." "$HOME/${to}/"
    '') dirMap}
    ${lib.concatMapStrings ({ from, to }: ''
      if [ -e "$HOME/${to}" ]; then
        mkdir -p "$backup/$(dirname "${to}")"
        cp -a "$HOME/${to}" "$backup/${to}"
      fi
      mkdir -p "$HOME/$(dirname "${to}")"
      cp -a "${src}/${from}" "$HOME/${to}"
    '') fileMap}
    echo "reseeded; the previous files are in $backup"
    echo "log out and back in for Plasma to pick them up"
  '';

  hideVideoBridge = pkgs.writeShellApplication {
    name = "hide-videobridge-window";
    runtimeInputs = [ pkgs.xdotool pkgs.xprop pkgs.coreutils ];
    text = ''
      # The Xwayland Video Bridge creates a tiny "capture" window that is meant
      # to be invisible, but KWin ignores its initial opacity hint and shows it
      # as a black rectangle. Re-apply the opacity property whenever the window
      # (re)appears. Needed by Sunshine's Xwayland capture.
      while :; do
        while read -r id; do
          [ -n "$id" ] || continue
          op=$(xprop -id "$id" _NET_WM_WINDOW_OPACITY 2>/dev/null | awk -F'= ' '{print $2}')
          if [ "$op" != "0" ]; then
            xprop -id "$id" -f _NET_WM_WINDOW_OPACITY 32c \
                  -set _NET_WM_WINDOW_OPACITY 0 2>/dev/null
          fi
        done < <(xdotool search --class xwaylandvideobridge 2>/dev/null)
        sleep 2
      done
    '';
  };

  # WirePlumber restores the saved profile before the rules are applied. If a
  # session ever stored "Analog Surround 4.0", that value wins over
  # nixos/modules/imac-audio.nix and the woofer path comes back after a
  # reboot. Force the working 2-channel duplex profile once the card exists.
  # This is the same guard as the openSUSE imac-audio-profile.service.
  audioProfile = pkgs.writeShellApplication {
    name = "imac-audio-profile";
    runtimeInputs = [ pkgs.pulseaudio pkgs.coreutils ];
    text = ''
      for _ in $(seq 1 30); do
        pactl set-card-profile alsa_card.pci-0000_00_1f.3 \
              output:analog-stereo+input:analog-stereo && exit 0
        sleep 1
      done
      echo "imac-audio-profile: built-in card did not appear" >&2
      exit 1
    '';
  };

  # Sessions move between the two systems as files, never through a shared
  # database: SQLite with WAL over CIFS corrupts, and the two systems run
  # different OpenCode patch versions. Export on the side that has the session,
  # import on the other.
  importChat = pkgs.writeShellApplication {
    name = "imac-import-chat";
    runtimeInputs = [ pkgs.opencode pkgs.coreutils ];
    text = ''
      file=''${1:-/mnt/suse-home/ilya/imac-chat.json}

      if [ ! -r "$file" ]; then
        echo "cannot read $file" >&2
        echo >&2
        echo "Export it on the system that owns the session:" >&2
        echo "  opencode session export <session-id> > ~/imac-chat.json" >&2
        echo >&2
        echo "Otherwise pass the path: imac-import-chat /path/to/export.json" >&2
        exit 1
      fi

      # The session is attached to a project; importing with the same directory
      # keeps it in the same project instead of creating a second one.
      exec opencode session import "$file" --directory "$HOME"
    '';
  };
in
{
  home.username = "ilya";
  home.homeDirectory = "/home/ilya";
  home.stateVersion = "26.05";

  home.packages = [
    audioProfile
    hideVideoBridge
    importChat
    reseed
    pkgs.xdotool
    pkgs.xprop
  ];

  # Seeded, not linked; see the header.
  home.activation.imacSeedDotfiles =
    lib.hm.dag.entryAfter [ "writeBoundary" ] (seedDirs + seedFiles);

  # The rule in nixos/modules/imac-audio.nix asks for stereo, but WirePlumber
  # checks the saved profile first. This makes the active profile match even
  # if that saved value is stale.
  systemd.user.services.imac-audio-profile = {
    Unit = {
      Description = "Set iMac built-in audio to analog stereo duplex";
      After = [ "wireplumber.service" "pipewire.service" ];
      Wants = [ "wireplumber.service" "pipewire.service" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${audioProfile}/bin/imac-audio-profile";
      RemainAfterExit = true;
    };
    Install.WantedBy = [ "default.target" ];
  };

  # `hide-videobridge-window` is in home.packages; the autostart entry calls it
  # by name. No application rewrites a .desktop file, but it is seeded with the
  # rest of ~/.config/autostart anyway.

  # Not managed here:
  #   - OpenCode's session database and auth.json are per-machine state under
  #     ~/.local/share/opencode; only ~/.config/opencode is seeded. Sessions
  #     travel as exports (imac-import-chat).
  #   - Dark Reader and the other browser extensions live in the browser
  #     profile, not in the system.
  #   - Material You colour generation is a pip-installed tool on the
  #     reference machine and has no Nix package; the colour schemes it
  #     produced are still seeded above, so the look survives without it.
}
