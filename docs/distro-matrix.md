# Distribution matrix

> **Status: REFERENCE on openSUSE Slowroll; NixOS 26.05 verified on the same
> machine.** Everything here was verified on openSUSE Slowroll, plus one NixOS
> 26.05 install (separate config). Every other distribution named in this file
> is **UNTESTED** — the rows describe what *should* work and the commands to set
> the parameter, not observed results.

What applies where. The reference system is openSUSE **Slowroll**, but
most of this is portable.

## Tested / supported matrix

The honest summary. A blank cell means nobody has checked, not that it works.

| Machine | Kernel | Distro | Display 5K | Backlight | P3 | Audio | Status |
|---|---|---|---|---|---|---|---|
| A2115 / Ellesmere | 7.2.2-1-default | Slowroll | yes | yes | **UNTESTED** | yes | **VERIFIED** |
| A2115 / Ellesmere | 7.2.7-1-default | Slowroll | **UNTESTED** | — | — | yes (DKMS built) | **TESTING** |
| A2115 / Ellesmere | 7.2.x newer | Slowroll | ? | ? | ? | ? | **UNTESTED** |
| A2115 / Ellesmere | 7.3+ | any | no | — | — | — | patch will not apply |
| A2115 / 580X | any | any | ? | ? | ? | ? | **UNTESTED** |
| iMac18,3 | any | any | ? | ? | ? | ? | **UNTESTED** |
| A2115 / Ellesmere | 7.2.9 (nixpkgs pin) | NixOS 26.05 | **yes** — booted on metal, one 5120x2880 desktop | **yes** | **UNTESTED** | speakers verified on metal; headset capture not packaged | **VERIFIED (secondary system)** — display, audio and `s2idle` |
| Any | any | Fedora / Debian / Arch | ? | ? | ? | ? | **UNTESTED** |

Notes on the rows:

- **7.2.7 audio is verified, display is not.** `dkms status` lists
  `snd-hda-macbookpro/0.2` built for 7.2.7, so the codec half is done. The
  patched `amdgpu` has only ever been built for 7.2.2 — the 7.2.7 object tree
  contains no modules. So the question "is this tied to 7.2.2, or was 7.2.2 just
  the first one tried?" is **still open**.
- **7.3+ is a hard stop, not a risk.** The six patches target the 7.1.x–7.2.x
  amdgpu series. They will not apply without re-porting.
- **Every other distro row is UNTESTED except NixOS 26.05.** This file gives the
  commands to set `tiled_stitch` on each, which is not the same as having run
  them. The NixOS result comes from a separate config on the same machine, not
  from this repo's scripts.
- **Suspend on NixOS:** `s2idle` resumes, `deep` S3 hard-hangs — see
  [`sleep.md`](sleep.md). The openSUSE reference has not been re-tested; expect
  the same platform behaviour.

## Why Slowroll and not Tumbleweed

Worth recording, since it affects how much of this documentation is necessary.

**Slowroll is a rolling release** like Tumbleweed — it will never be more stable
than a fixed release. What differs is the *chance*: changes pass through openQA
testing on the Slowroll staging ring before landing. For a machine that needs
hand-tuned hardware support, that is the correct upstream.

| | Tumbleweed | **Slowroll** | Fixed release |
|---|---|---|---|
| Roll cadence | daily | gated by openQA | none between releases |
| Hardware support | newest | current-ish | older but stable |
| DKMS rebuilds | every kernel | every kernel | rarely |
| Regression risk | high | **moderate** | low |
| Snapper rollback | yes | **yes** | snapshot-based |

It suits this machine because the failure mode is *not* "too old a kernel for new
hardware" — the A2115's 5K panel is handled by a long-settled `amdgpu` feature.
It **is** "a kernel or Mesa update regressing something hand-tuned." Slowroll's
gating plus snapper rollback addresses exactly that.

Two consequences to keep in mind:

- The `kernel-default` **zypper lock** is a deliberate ongoing decision, not a
  temporary pause. On any rolling release the held kernel accumulates drift.
  Decide deliberately when to move it, then re-verify the 5K config and the audio
  DKMS module afterwards.
- Community 5K fixes target **Arch**, not Slowroll (see
  `THIRD_PARTY_NOTICES.md`). Portable pieces — including jackdanyell's CS8409
  driver and Mark Pronkin's explicitly multi-distro patcher — do transfer, so
  staying on Slowroll does not mean waiting on audio work.

---

## Tier 1: hardware properties, not distro properties

Mostly portable in principle. The exception is the 5K panel row above, which is **verified on one machine only** — treat it as such until someone reproduces it elsewhere.

| Item | Notes |
|---|---|
| Seamless 5K on the A2115 panel | **Not portable as previously claimed.** It needs a **patched `amdgpu`** (see `patches/amdgpu-5k/`) built into a custom initramfs, plus `amdgpu.tiled_stitch=-1`. Verified on **openSUSE Slowroll, kernel 7.2.2-1-default** only. Portability to other kernels or distros is **not established**. |
| `imac-reapply` / `imac-update` model | An idempotent script that re-establishes local customisations after an update. Valid anywhere; the checks inside need per-distro edits. |
| The `cs8409` audio DKMS module | Tied to this **hardware**, so it follows the machine across distros. |
| PipeWire chain format | The syntax is portable, but the **coefficients are tuned to these speakers** and must be re-measured on different hardware. |
| Resolve env-var wrapper | Portable in principle. `QT_ENABLE_HIGHDPI_SCALING=1` is Qt 5.15-specific; Qt6 enables high-DPI by default. |

## Tier 2: the seamless 5K recipe, per distro

Three things are required. This list previously said one, which is what made the recipe look portable when it is not.

1. **A patched `amdgpu`** built from `patches/amdgpu-5k/` — stock amdgpu has no `tiled_stitch` parameter at all.
2. **A custom initramfs containing that module**, loaded by the boot entry.
3. **The kernel command line parameter** below.

**Kernel command line** — append to your boot entry's `options=` line:

```
amdgpu.tiled_stitch=-1
```

| Distro | Where to put it |
|---|---|
| openSUSE | `/boot/efi/loader/entries/*.conf`, `options=` line |
| Arch | `/boot/loader/entries/*.conf`, or `/etc/kernel/cmdline` + `grub-mkconfig` |
| Fedora | `grubby --update-kernel=ALL --args=amdgpu.tiled_stitch=-1` |
| Debian/Ubuntu | `/etc/default/grub.d/` snippet, or `GRUB_CMDLINE_LINUX_DEFAULT` |
| NixOS | `boot.kernelParams` |

Reboot required. Verify with:

```bash
grep tiled_stitch /proc/cmdline                          # expect -1
cat /sys/module/amdgpu/parameters/tiled_stitch           # expect -1
```

Both read `-1` on the reference system — see `docs/tiled-5k.md`. Expect `1` to
be wrong: it has never been verified here.

**A patched `amdgpu` is required.** You may read that no patched driver is
needed — that is wrong. A stock `amdgpu` has no `tiled_stitch` parameter at all,
so there is nothing to set. The six patches in
`patches/amdgpu-5k/` and the patched initramfs are the whole point; see
`docs/tiled-5k.md` and `docs/recovery.md`.

Beyond the patch and the parameter, nothing else was needed on the reference
system: no EDID override, no per-connector fixes. If you *do* get a seam with
the patch applied, the likely difference is **fractional scaling** — force scale
`1` first.

### NixOS (experimental)

The `nixos/` directory and the root `flake.nix` express the same six patches as
`boot.kernelPatches` on `linuxPackages_7_2`, with `amdgpu.tiled_stitch=-1` and
`acpi_backlight=video` in `boot.kernelParams`. nixpkgs is pinned to the last
commit that still ships **7.2.9**, because the patch stack targets that series.

Verified: the flake installs and boots a Plasma 6 Wayland VM, all six patches
apply to pristine 7.2.9 at `--fuzz=0`, the patched kernel and the full system
closure build on the iMac, and on 2026-12-08 the system was installed onto the
internal disk (`p3` ESP + `p7` btrfs root) with openSUSE still the default EFI
entry. Not verified: the panel, backlight, ICC profile, and headset capture on
NixOS itself. See `nixos/README.md` and `docs/boot-layout.md`.

## Tier 3: distro-specific, do not port

| Item | Why |
|---|---|
| **rusticl OpenCL workaround** | Only needed because openSUSE ships no OpenCL driver. Arch/Fedora/Debian all have a package — use it and delete this entire section. |
| **APR from source** | Only needed because openSUSE packages `apr-devel` but not the runtime. Every other distro ships `libapr1` normally. |
| **SDDM greeter DPI wrapper** | KDE + X11 greeter specific. Irrelevant on GNOME. Less useful as greeters move to Wayland. |
| **BLS entries, kernel lock** | openSUSE uses `systemd-boot` + dracut + BLS. Other distros use GRUB or different layouts. |
| **`imac-update` internals** | Calls `zypper`, prunes BLS entries, and uses a zypper package lock. Needs rewriting per package manager. |

### OpenCL packages by distro

| Distro | Package | Exists? |
|---|---|---|
| Arch | `mesa` (includes rusticl) | yes |
| Fedora | `mesa-libclc`, rusticl ICD | yes |
| Debian/Ubuntu | `mesa-opencl-icd` | yes |
| **openSUSE** | **none** | **no — workaround required** |

## Tier 4: never do this

```
amdgpu-stackC-async.ko
```

Known-bad, and must never be installed or loaded.

The patched driver is not a misdiagnosis — it is what runs. `docs/hardware.md` records the measurement that settles it; see `docs/hardware.md#the-amdgpu-that-is-actually-loaded`.