# iMac 5K (A2115) — seamless tiled 5K on Linux

**Goal: one seamless 5120x2880 desktop across both panels, no seam**

> [!NOTE]
> **The vendored 5K patches are not blanket-MIT.** The six files under
> `patches/amdgpu-5k/` have three different provenances: one verbatim upstream
> kernel backport and three original fixes (both **GPL-2.0-only** as kernel
> patches), and two derived from community work that is **MIT on the evidence
> available**. One upstream, `mcirsta`, publishes no licence at all, so its
> contribution rests on an inference rather than a grant.
>
> This only matters if you intend to redistribute them inside a product.
> Cloning, building, and using them is not the concern. Per-patch terms are in
> [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md#licensing-of-the-vendored-patches--unresolved).

## Vocabulary

Two terms appear everywhere below and are worth defining once:

- **ESP** — the EFI System Partition that systemd-boot reads, `/boot/efi` (p1).
  **197 MiB**, and normally holds exactly **one** openSUSE kernel+initrd pair.
  This is the binding constraint on updates: two kernels do not fit, and this is
  why a kernel update has to prune carefully. On this machine it also carries a
  temporary copy of the NixOS pair so NixOS is selectable from the same menu;
  that copy is why the partition is 96% full and must be removed before any
  openSUSE kernel update (see `docs/boot-layout.md`).
- **XBOOTLDR** — a second FAT partition, `/boot/efi-xbootldr` (p4 after the
  2026-10 renumber), 3.7 GiB, used for staging. systemd-boot on this machine
  reads **only the ESP**, so anything placed solely on XBOOTLDR is not bootable.

## Two routes, one machine

This repository carries **two working ways** to run Linux on an iMac19,1 /
A2115 (27-inch, 2019). They share the same hardware work — the six `amdgpu`
patches, the 7.2.x kernel-series pin, and the 5K boot parameters — and differ
in how the system is built and maintained.

| | **Route A — openSUSE** | **Route B — NixOS** |
|---|---|---|
| Documentation | the rest of this README and `docs/` | [`nixos/README.md`](nixos/README.md) |
| Status | **reference install** — every hardware claim was measured here | installed on the internal disk, booted on metal: 5K panel, backlight, audio and Wi-Fi verified |
| Package management | `zypper`, DKMS, `sdbootutil`, `snapper` | a flake; every rebuild is a new generation with rollback |
| Kernel updates | hooks rebuild the patched module per kernel | `nixos-rebuild switch --flake .#imac` |
| Choose it if | you want a conventional distro and are comfortable with the local scripts | you want the machine described in one file and cheap rollback |

Route A is the mature path. Route B is newer: it is running daily-driver shape,
but its remaining gaps (headset capture, cold boot) are listed honestly in
`nixos/README.md` rather than hidden here. **Suspend works under NixOS on this
hardware with `s2idle`**; `deep` S3 hard-hangs, see [`docs/sleep.md`](docs/sleep.md).

On the reference machine both are installed, and **openSUSE is still the default
boot entry** — NixOS is one menu entry away, used as a lab with a promotion path.
The two do not share a home directory; `nixos/README.md` explains the read-only
mount used for one-way copies and how chat sessions move between them.

Both routes assume the same constraints:

- **The 5K patches are pinned to the 7.1.x–7.2.x amdgpu series.** They refuse to
  apply outside that range on purpose. A 7.3+ kernel needs the patches re-ported
  by a human, not re-run. Until that happens, a kernel bump gives you a stock
  `amdgpu` — which has **no `tiled_stitch` parameter at all** — and you boot to
  **one tile instead of two, with nothing logged as an error.** This is the single
  most likely way to lose your display, and it looks like a hardware fault.
- **Nothing here is upstream.** No part of this is in the kernel, DKMS, or
  systemd-boot. It is all local patches and scripts on one disk.

Pick Route A for a normal distro with these patches applied by scripts. Pick
Route B for a declarative system where a bad change is one menu entry away from
being undone.

## Reference system

Every claim in this repository was verified on exactly this configuration.
Anything not verified on it is labelled EXPERIMENTAL, BROKEN, SUPERSEDED or
UNTESTED in the page that discusses it.

| | |
| --- | --- |
| **Machine** | iMac 19,1 / A2115 (27-inch, 2019), firmware 2094.80.5.0.0 — **VERIFIED** |
| **CPU** | Intel Core i5-8500 — **VERIFIED** |
| **GPU** | Radeon RX 570X (Ellesmere, `polaris10`, 4 GiB), subsystem Apple `[106b:019e]` — **VERIFIED** |
| **iGPU** | Intel UHD 630 `8086:3e92` at `00:02.0`, `i915` bound — **VERIFIED** |
| **RAM / storage** | 32 GB (2 × 16 GiB, 2667 MT/s); Samsung SSD 990 PRO 2 TB + HP P900 1 TB USB — **VERIFIED** |
| **Distro** | openSUSE Tumbleweed-Slowroll — **VERIFIED** |
| **Kernel** | 7.2.8-1-default, all six 5K patches applied — **VERIFIED** |
| **Desktop** | KDE Plasma 6 on Wayland — **VERIFIED** |
| **Display** | 5120×2880, one CRTC driving both tiles, `amdgpu.tiled_stitch=-1` — **VERIFIED** |
| **Tile genlock** | **UNTESTED** — tiling is configured correctly; scanout phase never measured |
| **Audio codec** | DKMS `snd-hda-macbookpro/0.2` — **VERIFIED** |
| **Internal speakers** | 2-channel `analog-stereo` — **VERIFIED** |
| **Hardware encode** | iGPU H.264/HEVC/VP8 via VA-API on `/dev/dri/by-path/pci-0000:00:02.0-render` — **VERIFIED** |

The machine has run `7.2.2`, then `7.2.7`, and now runs **`7.2.8-1-default`**
with all six vendored 5K patches applied. Note that the DRM card and render
indices are **not stable across kernels** — use `/dev/dri/by-path/...`, not
`renderD12N`. `docs/tiled-5k.md` has the per-patch status and the checks for
telling the patched driver from the stock one.

**Full machine details** — firmware, board id, KDE version, initramfs generator,
kernel command line, per-patch status, `dkms` version — are in
`docs/reference-system.md`.

**Portability is not established.** One machine, one distro. The 5K patches are
upstream-verified for the **7.1.x–7.2.x** amdgpu series only; on a 7.3+ kernel
they will not apply and must be re-ported by a human. See
`docs/distro-matrix.md` for what applies where.


> [!IMPORTANT]
> **The 5K panel needs a patched `amdgpu`, and it is not stock.** It is
> installed as a normal module in
> `/usr/lib/modules/$(uname -r)/updates/amdgpu.ko.zst`, built from the
> six-patch stack in `patches/amdgpu-5k/`, `depmod`-ed so it wins over the
> in-tree copy, and carried into the initramfs by dracut. There is no
> `initrd-stackC` on this machine any more — that was the 7.2.2-era layout.
>
> Confirm what is actually loaded, because a stock driver boots a perfectly
> healthy display at the wrong resolution and logs nothing:
>
> ```bash
> cat /sys/module/amdgpu/srcversion    # 70C2409EDF22B8230F4866C = ours (7.2.8 rebuild)
>                                     # 4BFAA1013BED7E3FB557CF0 = stock -> one tile
>                                     # a rebuild changes the patched value; only the stock value is fixed
> modinfo -n amdgpu                   # .../updates/ = ours;  .../kernel/ = stock
> modinfo -p amdgpu | grep -c tiled_stitch   # must be 1
> ```
>
> A stock `amdgpu` has **no `tiled_stitch` parameter at all**, which is why
> `docs/tiled-5k.md` insists on decompressing `.zst` modules before asking
> `modinfo` about them — `modinfo -p` on a compressed file prints nothing, which
> reads as "absent" when it only means "unreadable".
>
> **Rebuilding the initramfs is the single most destructive thing you can do to
> this machine.** The one the package builds contains neither patched module,
> so it boots without the second tile and without the DKMS codec. See
> `docs/boot-layout.md` for the full sequence, and back up first:
>
> ```bash
> I=/boot/efi/opensuse-slowroll/$(uname -r)/initrd
> sudo cp -p "$I" ~/initrd.backup
> lsinitrd "$I" | grep -cE 'updates/amdgpu|updates/snd-hda-codec-cs8409'  # must be 2
> ```

---

## Route A — Quickstart (openSUSE)

Ordered. Do not skip step 3 — it is the one that cannot be recovered from
remotely, and it is also the step that silently costs you the second tile if you
get it wrong.

```bash
git clone https://github.com/zL00OL/imac-linux.git
cd imac-linux

# 1. Read this first. It explains the failure you are most likely to have.
less docs/boot-layout.md

# 2. Install the tooling (hooks, helpers, patches, docs). This also links the
#    commands into /usr/sbin, because sudo's secure_path omits /usr/local/bin -
#    without that, `sudo imac-update` fails with "command not found".
sudo ./install.sh
#    It deliberately does NOT touch sudoers. Do that by hand, with a visudo check:
sed "s/^YOUR_USER/$USER/" sudoers/imac-brightness | \
  sudo tee /etc/sudoers.d/imac-brightness >/dev/null
sudo chmod 0440 /etc/sudoers.d/imac-brightness
sudo visudo -cf /etc/sudoers.d/imac-brightness      # must pass

# 3. Read-only diagnosis first. Paste this output when reporting an issue.
sudo ./scripts/imac-verify

# 4. THE DESTRUCTIVE STEP, and it is separate on purpose. Back up BEFORE any
#    kernel update. Do not skip it: the cold-boot failure documented in
#    docs/tiled-5k.md needs physical access to recover from.
#
#    Back up the root partition - that is where set_os-patched kernels and the
#    boot entries live, and it is the thing you cannot rebuild under time
#    pressure. 338G free on the reference machine; check yours with df -h /.
#    Root is p5 (p4 is XBOOTLDR; see docs/boot-layout.md for the renumber).
sudo dd if=/dev/nvme0n1p5 of=/mnt/doomsday/root-$(date +%Y%m%d).img bs=64M \
        conv=fsync status=progress
sync && sudo md5sum /mnt/doomsday/root-*.img | sudo tee /mnt/doomsday/SHA256SUMS

# 5. Kernel updates. The 45-amdgpu-5k hook builds the patched module for you,
#    but it takes 20-45 min and runs DETACHED - the new kernel is NOT safe to
#    boot until it finishes.
sudo imac-update --dry-run
sudo imac-update --kernel

# 6. WAIT for the build before rebooting.
journalctl -fu imac-amdgpu-build@<new-kver>
sudo imac-amdgpu-install --check --kver <new-kver>     # must not say "stock"
```

**The one rule:** never boot a kernel whose `--check` says `stock`. You will get
a single tile, and it will not tell you why.

## Route B — Quickstart (NixOS)

NixOS installs alongside the existing system rather than replacing it: a 1 GiB
ESP and a btrfs root in a free region or in an empty partition. macOS and the
openSUSE install are never touched. Full detail, including the exact layout used
on this machine, is in [`nixos/README.md`](nixos/README.md).

```bash
git clone https://github.com/zL00OL/imac-linux.git
cd imac-linux

# Build the system without installing anything (compiles the patched kernel).
nix build .#nixosConfigurations.imac.config.system.build.toplevel

# Inspect the plan first. It prints every device operation it would perform.
sudo nixos/metal-install.sh --dry-run

# Install into the largest unallocated gap, or take over an empty partition:
sudo nixos/metal-install.sh
sudo REPLACE_PART=3 nixos/metal-install.sh
```

The installer keeps openSUSE as the default boot entry. Select NixOS once from
the boot menu to prove it, then make it default with `efibootmgr` when you are
satisfied.

After the first boot, copy this repository into the NixOS home and rebuild:

```bash
git clone https://github.com/zL00OL/imac-linux.git ~/imac-linux
cd ~/imac-linux
sudo nixos-rebuild switch --flake .#imac
```

Never run `nix flake update`: it moves off 7.2.9 and the 5K patches stop
applying. On NixOS, `nix` works as your normal user (the daemon owns the store).

## Start here

> **Before you change anything:** read [`docs/recovery.md`](docs/recovery.md).
> The patched `amdgpu` lives only inside a custom initramfs, so a careless
> rebuild costs you the display — and on an unattended machine that means
> physical access to get back in.

```bash
# read-only diagnostic: is tiling actually on, and what is the seam made of?
sudo scripts/check-5k.sh
```

That script is the fastest way to tell *which* of the distinct failure modes you
have. Read `docs/tiled-5k.md` for what each result means and how to fix it.

---

## How it works

The panel is two 2560x1440 halves driven as **one logical display**. This is
called *tiling*, and it is a property of the DRM/KMS driver, not the desktop
environment. Because it happens below the display server, both the Wayland
session and the X11 greeter get it, and the desktop environment sees a single
5120x2880 output rather than two monitors.

Tiling is controlled by one kernel module parameter, **which only exists in the
patched driver** — stock `amdgpu` has 96 parameters and no `tiled_stitch`:

```
amdgpu.tiled_stitch=-1    # tile the two links into one framebuffer  (verified working)
```

`-1` is the value this machine boots with and the value verified to produce the
5120x2880 output. `=1` has **never been tested here** — do not treat it as an
alternative. If you are reproducing this, use `-1`.

The parameter is applied when the kernel command line is parsed, so a change
requires a reboot. Verify it is actually in effect rather than assuming:

```bash
# the kernel command line is the source of truth
grep tiled_stitch /proc/cmdline                   # expect: amdgpu.tiled_stitch=-1
cat /sys/module/amdgpu/parameters/tiled_stitch    # expect: -1 (verified on the reference system)
```

If `tiled_stitch` is not a parameter your kernel exposes, the driver has
dropped or renamed it — see `docs/tiled-5k.md#parameter-missing`.

---

## The three ways it goes wrong

These look similar but have different causes. Identify which one you have
before changing anything.

| Symptom | Cause | Start here |
|---|---|---|
| **No 5K at all** — one 2560x2880 tile, or a 3840x2160 fallback | The patched `amdgpu` is not in use. Either the initramfs is stock or the boot entry points at the wrong `initrd`. | [`docs/tiled-5k.md`](docs/tiled-5k.md) |
| **5K but with a visible seam** — a gap or displacement down the midline | Both tiles are up and the framebuffer is stitched, but the two CRTCs are not genlocked. | [`docs/tiled-5k.md#3-diagnosing-an-actual-seam`](docs/tiled-5k.md#3-diagnosing-an-actual-seam) |
| **Works, then fails on a cold boot** | The panel does not initialise; the machine is unreachable until a forced power cycle. This one is **still open**. | [Known fault below](#status) |

## Repo layout

| Path | |
|---|---|
| `docs/reference-system.md` | the machine every claim was verified on — full hardware, kernel, patch and DKMS identity |
| `docs/recovery.md` | **read this before changing anything** — how to get back from a black screen, a lost initramfs, or an unbound device |
| `docs/tiled-5k.md` | **the seam**: diagnosis and fixes — read this |
| `docs/boot-layout.md` | **read before `zypper up`** — why the ESP is too small for a kernel update, and the update order that works |
| `docs/kernel-updates.md` | the two modules a kernel bump silently drops |
| `docs/sleep.md` | **suspend/resume**: deep S3 hard-hangs; s2idle resumes cleanly, and how to pin it |
| `patches/amdgpu-5k/` | the six vendored 5K patches, pinned + SHA-256 + apply order (**not MIT** — see `THIRD_PARTY_NOTICES.md`) |
| `LICENSE` | MIT — covers **this repository's own scripts and documentation only** |
| `THIRD_PARTY_NOTICES.md` | upstream credits, and the terms the vendored patches keep |
| `docs/hardware.md` | machine facts, and which `amdgpu` actually loads |
| `docs/audio.md` | the CS8409 codec, **headset (EarPods) capture**, and the internal microphone level |
| `docs/brightness.md` | **panel brightness** — solved with `acpi_backlight=video`; also the firmware control path and the dead ends |
| `docs/igpu-and-quicksync.md` | **the hidden Intel iGPU** and hardware encoding — why it is invisible, how it is exposed, and how that is kept across kernel updates |
| `kernel/` | `kernel-install` hooks (set_os patch, ESP prune, amdgpu build) **and** the `imac-kernel-post-zypp` zypper commit plugin that replaces them under `sdbootutil` |
| `wireplumber/` | names the CS8409 codec's nodes "iMac Audio" / "iMac Microphone" instead of a part number (installed by the NixOS module, and by hand on openSUSE) |
| `docs/distro-matrix.md` | what applies on which distro |
| `docs/troubleshooting.md` | failure modes that cost time |
| `nixos/modules/` | the openSUSE customisations above, re-expressed as NixOS modules: audio profile + mic gain, Bluetooth, Wi-Fi powersave, sleep blocking, printing/Tailscale/Flatpaks, HiDPI greeter |
| `home/` | Home Manager: seeds the KDE, Konsole, Krohnkite and Stellarium settings from this machine; re-apply with `imac-reseed-dotfiles --force` |
| `firmware/brcm/` | the three Apple BCM4364 Wi-Fi blobs that no distribution packages (not redistributable) |
| `scripts/imac-verify` | **one command that says whether this machine works** — read-only; paste its output when reporting an issue |
| `scripts/check-5k.sh` | read-only 5K/tiling diagnostic |
| `scripts/imac-reapply` | re-apply local customisations after an update |
| `scripts/imac-audio` | **the audio path** — verify the loaded codec, install the patched driver, microphone diagnostics |
| `scripts/imac-brightness` | set panel brightness without the desktop (the slider works on its own now) |
| `scripts/imac-setos-patch` | exposes the iGPU by editing the kernel's EFI stub — finds the model table by content, refuses to guess |
| `scripts/imac-setos-install` | regenerates the patched kernel and the single boot entry after every kernel install; sets the EFI default too |
| `scripts/imac-kernel-post` | post-kernel step for `sdbootutil`: refuses unsupported kernels, patches set_os, prunes the ESP, starts the amdgpu build |
| `scripts/esp-prune-kernels` | keeps the ESP within capacity; called by the `97-` hook, which runs last |
| `scripts/imac-audio-fix` | **RETIRED** — would remove the driver that makes headset capture work; kept as a stub for the record, `--check` only |
| `scripts/imac-audio-module` | **RETIRED** — built the codec into `updates/ext01`, a path measured to lose the codec bind to DKMS. Kept for the record; the codec is installed with DKMS. See [docs/audio.md](docs/audio.md) |
| `scripts/imac-update` | update the distro, rebuild the codec, then re-apply |
| `scripts/imac-amdgpu-install` | **builds the patched amdgpu** for a kernel — the step a kernel update silently skips; `--check` reports whether the running module is ours |
| `install.sh` | **the only installer.** user-facing commands to `/usr/local/bin`, root/systemd helpers to `/usr/local/libexec`, hooks to `/etc/kernel/install.d`, the zypper plugin to `/usr/lib/zypp/plugins/commit`. `--dry-run` and `--uninstall` |
| `flake.nix` + `nixos/` | **Route B** — the same six patches as `boot.kernelPatches`, the hardware tweaks as modules, and Home Manager for the desktop. See [nixos/README.md](nixos/README.md) |

## Credits

This work stands on the community projects that made 5K iMacs on Linux possible
in the first place — see `THIRD_PARTY_NOTICES.md` for the full list and for what
each contributed. In particular:

- [BR1UHNz/retina-5k-imac-linux](https://github.com/BR1UHNz/retina-5k-imac-linux)
- [armin-haghi/imac-5k-display](https://github.com/armin-haghi/imac-5k-display)
- [MarkPronkin/imac5k-universal-linux-patcher](https://github.com/MarkPronkin/imac5k-universal-linux-patcher)
- [ahmadtv/omarchy-imac18-3](https://github.com/ahmadtv/omarchy-imac18-3) — audio driver, iGPU/P3, and the limiter analysis
- [jackdanyell/imac18-3-cs8409-linux-audio](https://github.com/jackdanyell/imac18-3-cs8409-linux-audio)

The `amdgpu.tiled_stitch` parameter itself is upstream Linux kernel work from the
AMD graphics team.

## Status

**Tiled 5K: working as a configuration, genlock unmeasured.** One 5120x2880
desktop, one CRTC driving both tiles, correct 2560x2880 tile timing on both
links, `tiled_stitch=-1`, no GPU resets. That depends on a **patched `amdgpu` in
`updates/`** plus a rebuilt initramfs, not on stock driver code.

"Genlock unmeasured" is deliberate: the tiling is verifiably configured, but
whether the two links are scanout-synchronised has never been measured, and
there is no read-only way to ask. `docs/tiled-5k.md` has the log evidence and
the measurement tiers. Rebuilding the initramfs remains the single most
destructive thing you can do to this machine — see `docs/boot-layout.md`.

**Audio: working, and verified rather than assumed.** The internal speakers play
on the 2-channel `analog-stereo` enumeration, with no configuration change
required. The old "rear pair works, front pair silent" symptom was not a broken
amplifier path — it was the codec enumerating as a 4-channel sink
(`analog-surround-40`), where only the woofer path misbehaves. The codec itself
is a DKMS module (`snd-hda-macbookpro/0.2`), verified by srcversion against the
loaded module. See `docs/audio.md`.

The openSUSE route (A) covers the **display** and the **audio codec**, and
nothing else: printers, Bluetooth, the greeter, GPU compute, sleep and Plymouth
were worked on at some point and removed there as out of scope; they remain in
the git history if you want them back. The NixOS route (B) also ports the
Bluetooth/AirPods settings, printer queue, Flatpaks, power behaviour and greeter
scaling, because on that side they are a few declarative lines rather than a
maintenance burden. See `nixos/README.md` for the exact list and the two items
that are deliberately not ported.

**Known remaining faults:**

- **Cold-boot 5K failure.** The panel sometimes fails to initialise on a cold
  boot, which on an unattended machine means physical access to recover. Root
  cause is traced to an insufficient AUX-wake retry budget in the DP
  link-training loops. **Still unfixed.** A patch that appears to address it
  exists — see `docs/kernel-updates.md` — but it is not yet built or verified
  here.
- **Microphone: ALSA capture works, PipeWire reads literal zeros — an upstream
  limitation.** Measured, not inferred: `arecord -D hw:0,0` returns full-scale
  signal (rms ≈ 120M, 30 significant bits), while `pw-record` against the
  PipeWire source returns 264600 samples of which **nonzero: 0** — literal
  silence, unchanged at 200% volume. Neither the hardware nor the patched codec
  is at fault. `jackdanyell/imac18-3-cs8409-linux-audio` (the DKMS source here)
  lists "microphone support may be incomplete" under Known Limitations, and
  `davidjo/snd_hda_macbookpro` issue #156, "Microphone not working on iMac 18,3
  27 5K", is **open** with the author writing "I dont have an iMac so I cant
  really do anything about this". An independent report on this exact hardware
  confirms capture works at the ALSA level.
  **Practical upshot:** `arecord -D hw:0,0` works today for recording and
  transcription. Browsers, OBS and anything else on PipeWire get silence, and no
  user-space configuration is known to fix that, because PipeWire is not
  receiving samples at all. See [docs/audio.md](docs/audio.md#internal-microphone--three-faults-and-the-third-is-upstream).

- **A speaker EQ is not achievable.** PipeWire's `filter-chain` module fails to
  initialise on this machine, and with `nofail` it fails silently — audio
  bypasses the EQ while every tool reports success. This is also why the
  Apple-derived tuning in the repo is parked.

**Removed, with measurements:**

- **Plymouth.** Deleted. It never once rendered on this panel, and a boot
  through `initrd-stackC-ply` stalled before the network came up. Measured as
  harmful; the backup is retained.

`docs/audio.md` records what is broken as carefully as what works, including the
approaches that were tried and did not work.
