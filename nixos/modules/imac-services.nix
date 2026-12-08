# Services and applications that the reference openSUSE install runs.
#
# Choices that are not automatic are documented in nixos/README.md:
# AmneziaVPN and ClashMi have no nixpkgs package, so the equivalents below are
# clash-verge-rev and mihomo. Flatpaks are installed from flathub on boot; the
# two apps that exist natively (Spotify, Telegram) stay native and are not
# duplicated as Flatpaks.
{ pkgs, lib, ... }:

let
  flatpaks = [
    "com.bitwarden.desktop"
    "com.bitwig.BitwigStudio"
    "com.dec05eba.gpu_screen_recorder"
    "com.obsproject.Studio"
    "com.vscodium.codium"
    "dev.lizardbyte.app.Sunshine"
    "net.sonic_pi.SonicPi"
    "org.blender.Blender"
    "org.fedoraproject.MediaWriter"
  ];

  flatpakInstall = pkgs.writeShellScript "imac-flatpak-install" ''
    set -u
    flatpak="${pkgs.flatpak}/bin/flatpak"

    # The system installation is what flatpak(1) uses as root and what the
    # portal exposes to the desktop.
    "$flatpak" remote-add --system --if-not-exists flathub \
      https://flathub.org/repo/flathub.flatpakrepo || exit 1

    rc=0
    ${lib.concatMapStrings (app: ''
      if ! "$flatpak" install --system --noninteractive -y flathub ${app}; then
        echo "imac-flatpak: could not install ${app}" >&2
        rc=1
      fi
    '') flatpaks}
    exit $rc
  '';
in
{
  # --- printing: HP LaserJet M141w -----------------------------------------
  #
  # Driverless: the queue on the reference machine is
  #   ipp://NPIC6E989.local/ipp/print
  # and needs mDNS resolution, so Avahi's NSS module has to be enabled. No PPD
  # is required ("everywhere" tells CUPS to ask the printer).
  services.printing.enable = true;
  services.printing.drivers = [ pkgs.hplip ];

  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  hardware.printers = {
    ensurePrinters = [
      {
        name = "HP_M141w";
        description = "HP LaserJet M141w";
        deviceUri = "ipp://NPIC6E989.local/ipp/print";
        model = "everywhere";
      }
    ];
    ensureDefaultPrinter = "HP_M141w";
  };

  # --- Tailscale ------------------------------------------------------------
  # tailscaled starts unauthenticated on a fresh install. Run
  #   sudo tailscale up
  # once to join the tailnet (the reference machine is "imac",
  # 100.80.134.52).
  services.tailscale.enable = true;

  # --- Clash ---------------------------------------------------------------
  # ClashMi, used on the reference machine, has no nixpkgs package. These are
  # the maintained equivalents; profiles/subscriptions are per-user files and
  # are not in this repository.
  environment.systemPackages = with pkgs; [
    clash-verge-rev
    mihomo
    system-config-printer
  ];

  # --- Flatpaks from the reference machine ---------------------------------
  # A failure here must not fail the boot: flathub can be unreachable.
  systemd.services.imac-flatpak-apps = {
    description = "Install the reference machine's Flatpak applications";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "flatpak-system-helper.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = flatpakInstall;
    };
    unitConfig = {
      # Do not mark the system degraded when a flathub download fails.
      SuccessExitStatus = "0 1";
    };
  };
}
