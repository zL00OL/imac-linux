# Baseline shared by the iMac and the development VM.
#
# This deliberately describes a normal Plasma 6 desktop, not the reference
# machine's every setting: the user-level customisations (dock, Krohnkite,
# Konsole transparency, Dark Reader, Stellarium location…) live in
# ~/.config and are not NixOS options. See nixos/README.md for what carries
# over and what has to be copied by hand.
{ config, pkgs, lib, ... }:
{
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;

  networking.networkmanager.enable = true;
  networking.firewall.allowedTCPPorts = [ 22 ];
  services.openssh.enable = true;

  time.timeZone = "Europe/Moscow";
  i18n.defaultLocale = "en_US.UTF-8";

  # Same desktop as the openSUSE install: KDE Plasma 6 on Wayland.
  services.xserver.enable = true;
  services.desktopManager.plasma6.enable = true;
  services.displayManager.sddm.enable = true;
  services.displayManager.sddm.wayland.enable = true;
  services.displayManager.defaultSession = "plasma";

  # The Wayland greeter runs as the sddm user, and nixpkgs does not add it to
  # video/render. Without that it cannot open /dev/dri, Mesa gets no EGL
  # device, and the greeter crash-loops in libPlasmaQuick ("Everything else
  # failed. Need to put Greeter in emergency mode.").
  users.users.sddm.extraGroups = [ "video" "render" ];

  # AirPods are the primary audio output. Without this the adapter is dead.
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
  security.rtkit.enable = true;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  services.flatpak.enable = true;
  programs.kdeconnect.enable = true;
  zramSwap.enable = true;

  # Electron/Chromium apps pick Wayland instead of XWayland.
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  users.users.ilya = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" "input" "audio" ];
  };

  environment.systemPackages = with pkgs; [
    git
    vim
    curl
    wget
    htop
    pciutils
    usbutils

    # The daily set from the reference machine.
    kdePackages.konsole
    kdePackages.dolphin
    firefox
    chromium
    telegram-desktop
    spotify
    prismlauncher
    equibop
    stellarium
    kdePackages.bluedevil   # AirPods: pairing UI in the Plasma applet
    opencode                # the agent; sessions are exported/imported by hand
  ];

  system.stateVersion = "26.05";
}
