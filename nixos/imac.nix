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
  imports = [
    ./configuration.nix
    ./hardware-imac.nix
    ./modules/imac-desktop.nix
    ./modules/imac-audio.nix
    ./modules/imac-bluetooth.nix
    ./modules/imac-network.nix
    ./modules/imac-power.nix
    ./modules/imac-services.nix
  ];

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
  # mem_sleep_default=s2idle: deep S3 hard-hangs on resume here; s2idle
  # (suspend-to-idle) resumes cleanly. See docs/sleep.md.
  boot.kernelParams = [
    "amdgpu.tiled_stitch=-1"
    "acpi_backlight=video"
    "mem_sleep_default=s2idle"
    "mitigations=auto"
  ];

  boot.extraModprobeConfig = ''
    options snd_hda_intel model=imac power_save=0 power_save_controller=N
  '';

  hardware.enableRedistributableFirmware = true;
  services.xserver.videoDrivers = [ "amdgpu" ];

  # --- Wi-Fi: Apple BCM4364 -------------------------------------------------
  # No distribution's linux-firmware ships the Apple BCM4364 blobs, so
  # brcmfmac probes, fails to load firmware, and NetworkManager never sees an
  # interface. These three files are copied from the working openSUSE install
  # (/lib/firmware/updates/brcm, where they are owned by no package) and are
  # not redistributable; see firmware/README.md.
  hardware.firmware = [
    (pkgs.runCommandLocal "imac-brcm4364-firmware" { } ''
      install -Dm644 ${../firmware/brcm/brcmfmac4364b2-pcie.bin} \
        $out/lib/firmware/brcm/brcmfmac4364b2-pcie.bin
      install -Dm644 ${../firmware/brcm/brcmfmac4364b2-pcie.clm_blob} \
        $out/lib/firmware/brcm/brcmfmac4364b2-pcie.clm_blob
      install -Dm644 ${../firmware/brcm/brcmfmac4364b2-pcie.txt} \
        $out/lib/firmware/brcm/brcmfmac4364b2-pcie.txt
    '')
  ];

  # --- the other operating system ----------------------------------------
  #
  # openSUSE stays the stable system on this machine while NixOS is proven, so
  # NixOS needs to see the stable home for one-off copies: the OpenCode export,
  # auth.json, documents. Read-only and nofail: if the partition is ever
  # removed, NixOS still boots. Never share a live home directory between two
  # running systems — use the NAS for documents and this mount for taking
  # copies.
  #
  # The subvolume is `@/home`, not `@home`: openSUSE nests /home *inside* @, so
  # the path from the filesystem root goes through @. (`subvol=@home` fails with
  # "fsconfig() failed: No such file or directory" — and with nofail that is a
  # silent non-mount.) openSUSE's own fstab says /@home, which does not exist
  # either; do not copy it.
  fileSystems."/mnt/suse-home" = {
    device = "/dev/disk/by-uuid/1706cca7-206b-4c12-b596-f5079d2d024f";
    fsType = "btrfs";
    options = [ "ro" "subvol=@/home" "nofail" "x-systemd.device-timeout=10" ];
  };

  # The BCM4364 does not come back from suspend: the interface survives but the
  # radio is deaf (scans return nothing). A driver reload is enough, and
  # NetworkManager reconnects on its own. s2idle resume is enabled; deep S3
  # still hard-hangs, so mem_sleep_default=s2idle keeps the hook relevant.
  powerManagement.resumeCommands = ''
    modprobe -r brcmfmac_wcc 2>/dev/null || true
    modprobe -r brcmfmac 2>/dev/null || true
    sleep 2
    modprobe brcmfmac
  '';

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
