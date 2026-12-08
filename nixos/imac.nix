# The real machine: iMac19,1 / A2115, Radeon Pro 580X (Ellesmere).
#
# Everything here is derived from the openSUSE path in this repository. The
# pieces that are hardware work — the six amdgpu patches, the kernel series
# pin, the boot parameters — are the same; only the mechanism is NixOS.
{ config, pkgs, lib, ... }:
let
  # Order matters: this is a stack, not a list of alternatives.
  # patches/amdgpu-5k/README.md explains what each one contributes.
  amdgpuPatches = [
    "imac5k-lean-core-7.2.x.patch"
    "imac5k-stitch-layer-7.x.patch"
    "imac5k-stitch-hide-slave.patch"
    "amdgpu-hpd-skip-during-reset.patch"
    "amdgpu-vce-suspend-in-reset.patch"
    "amdgpu-vce3-ring-align-mask.patch"
  ];
in
{
  imports = [ ./configuration.nix ./hardware-imac.nix ];

  networking.hostName = "imac";

  # A fresh ESP on the NixOS system's own disk (recommended: an external SSD).
  # Do NOT point this at the openSUSE ESP: it has no room for a kernel pair and
  # the existing entry is the fallback. See docs/boot-layout.md.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # --- the 5K panel -------------------------------------------------------
  #
  # The patch targets 7.1.x–7.2.x and will not apply to a newer series.
  # flake.nix pins nixpkgs to a commit whose linuxPackages_7_2 is 7.2.9.
  boot.kernelPackages = pkgs.linuxPackages_7_2;

  boot.kernelPatches = map
    (p: {
      name = lib.removeSuffix ".patch" p;
      patch = ../patches/amdgpu-5k + "/${p}";
    })
    amdgpuPatches;

  # The patched module must be in the initramfs, otherwise the panel is
  # already lit by the time it loads. Mirrors the openSUSE initrd.
  boot.initrd.kernelModules = [ "amdgpu" ];
  boot.kernelModules = [ "amdgpu" "snd_hda_intel" ];

  # tiled_stitch=-1 is what turns the two tiles into one 5120x2880 output.
  # acpi_backlight=video is what makes panel brightness respond.
  boot.kernelParams = [
    "amdgpu.tiled_stitch=-1"
    "acpi_backlight=video"
    "mitigations=auto"
  ];

  boot.extraModprobeConfig = ''
    options snd_hda_intel model=imac power_save=0 power_save_controller=N
  '';

  hardware.enableRedistributableFirmware = true;
  services.xserver.videoDrivers = [ "amdgpu" ];

  # --- known gaps on this path -------------------------------------------
  #
  # Audio: the speakers and the headphone jack come up on the in-tree CS8409
  # driver. Headset *capture* (EarPods microphone) needs jackdanyell's patched
  # codec, which ships here as a DKMS module (scripts/imac-audio) and has no
  # NixOS packaging yet. AirPods are Bluetooth and unaffected.
  #
  # P3 / the Apple factory ICC profile: a per-machine file, copied by hand.
  #
  # Neither gap is hidden: nixos/README.md lists what is verified and what is
  # not, and docs/distro-matrix.md says the same thing in table form.
}
