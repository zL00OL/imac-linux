# Hardware and quirks

> **Status: VERIFIED (machine identity).**
> Hardware facts read off the reference machine. Where a quirk is listed it
> is observed behaviour, not inference. The GPU is recorded by ASIC family
> rather than marketing name — see `docs/reference-system.md`.

## What it is

| | |
|---|---|
| Model | iMac 19,1 / A2115 ("iMac (Retina 5K, 27-inch, 2017)") |
| Board | Mac-AA95B1DDAB278B95 |
| System ID | *(redacted — stable hardware fingerprint)* |
| CPU | Intel Core i5-8500, 6 threads, x86-64 |
| RAM | 32 GB (2 × 16 GiB, 2667 MT/s); `MemTotal` 31.22 GiB |
| GPU | AMD Ellesmere / Radeon RX 470-580 family (`polaris10`), 4 GiB VRAM |
| Kernel driver | `amdgpu`, **patched** (6-patch 5K stack), from `updates/` and the initramfs |
| Display | 5120x2880, tiled by `amdgpu.tiled_stitch=-1` |

## The amdgpu that is actually loaded

Two `amdgpu` builds exist under `/lib/modules/<kver>/`:

```
updates/amdgpu.ko.zst                           ours, patched       <- loaded
kernel/drivers/gpu/drm/amd/amdgpu/amdgpu.ko.zst stock               <- unused
```

`updates/` wins the module search, so `modinfo -n amdgpu` resolves to the patched
copy. The stable tests are that path and the presence of `tiled_stitch`; the
srcversion is not stable because a rebuild changes it.

### Measured state (2026-12-08, `7.2.8-1-default`)

```
LOADED module     /sys/module/amdgpu/srcversion = 70C2409EDF22B8230F4866C
                  97 module parameters (stock has 96; the extra one is tiled_stitch)

updates/amdgpu.ko.zst            srcversion = 70C2409EDF22B8230F4866C  <- ours
kernel/.../amdgpu.ko.zst         srcversion = 4BFAA1013BED7E3FB557CF0  <- stock
```

The 7.2.8 module has been rebuilt since the reference measurement
(`31F26E96354E3264CF28120`), which is why both patched values appear in the
records. Any value other than the stock one is ours.

### The 7.2.2-era confusion this section used to record

On 7.2.2 the patched module was loaded from a custom `initrd-stackC` and did not
exist under `/lib/modules`; `modinfo` therefore reported only the stock copy,
which led an earlier version of this page to call the running driver stock. That
layout is gone: on 7.2.8 the module lives in `updates/` and dracut carries it
into the initramfs. The lesson still holds — judge the running driver by
`/sys/module/amdgpu/srcversion` plus `tiled_stitch`, not by the mere presence of
a file.

### Consequences

- **Do not rebuild the initramfs without the patched module.** A stock `amdgpu`
  cannot accept `amdgpu.tiled_stitch` at all — the parameter does not exist in it
  — so a stock initramfs means losing the second tile and with it the 5120x2880
  desktop. See `docs/tiled-5k.md`.
- The patched build comes from `patches/amdgpu-5k/` in this repository, pinned
  and hashed. See `patches/amdgpu-5k/README.md` and `docs/kernel-updates.md`.
- Loose files like `~/5k-build-c/amdgpu-stackC-stitch.ko` are leftovers from
  the 7.2.2-era builds. They are not loaded and not needed.
- The patched module must be rebuilt for **every** kernel, and its vermagic must
  match the kernel it is loaded into.

## Known-bad: never install this

```
amdgpu-stackC-async.ko
```

## Quirks that caused real problems

### Xorg reports 96 DPI on the 5K panel

The greeter runs on Xorg (SDDM), which reports a 96 DPI screen of
1354x762 mm — it ignores the EDID physical size of 600x340 mm (~217 DPI).
Any theme that sizes its UI from the reported DPI therefore draws 1:1 into a
5120x2880 root window and looks tiny.

The user session is Plasma on Wayland and is unaffected. This is a
greeter-only problem. Fix in `docs/audio.md#sddm`.

### Network: IPv6-only hosts fail silently

`archive.apache.org` resolves **only** to IPv6 (`2a01:4f9:1a:a084::2`) and this
machine has no working IPv6 route. `wget` follows the AAAA record, fails, and
leaves **0-byte files** rather than erroring clearly. This cost real time and
looks like a flaky network when it is not.

Use `wget -4` / `curl -4` when a download produces an empty file.

### Mesa packaging differs from expectation

`rpm -q mesa` reports "not installed" on a working OpenGL system. Mesa is split
across `Mesa-dri`, `Mesa-libGL1`, `Mesa-libEGL1`, `libgbm1`, `libglvnd` under
openSUSE naming. Verify by asking who owns the driver:

```bash
rpm -qf /usr/lib64/dri/radeonsi_dri.so
# -> Mesa-dri-<version>
```

Working renderer on this machine: `radeonsi, polaris10, ACO, DRM 3.64`, Mesa
26.2.2, OpenGL 4.6.

### Kernel version string formats differ

`uname -r` gives `7.2.2-1-default`; `rpm` gives `7.2.2-1.1`. The flavour sits in
the middle, so naive string comparison of the two always mismatches. Compare the
**version** component only, or use `sort -V` on rpm output.

### `grep -q` in a pipeline under `set -o pipefail`

Returns **141** (SIGPIPE) even on a match, because `grep -q` exits at the first
hit and closes the pipe while the producer is still writing. Under
`set -o pipefail` this surfaces as a false failure. Capture the output and test
it, or drop `-q`.

This caused several false "missing" reports in scripts here.

### `ldconfig` is not on a minimal sudo PATH

Under `sudo -S` the PATH may not include `/usr/sbin`, so `command -v ldconfig`
fails even though the binary is at `/usr/sbin/ldconfig`. Use absolute paths or
probe several known locations.

## Kernel and ESP

- Held by a **real zypper lock** on `kernel-default` (`sudo zypper addlock
  kernel-default`; check with `zypper locks`). The old
  `/etc/zypp/constraints.d/kernel-block.const` file is not read by zypper and
  did not hold anything — 7.3.5 installed while `zypper locks` was empty.
  7.3.7 landed the same way on 2026-12-06, about two hours before the lock file
  was written; it is installed but never booted.
- With `sdbootutil`, the kernel-install hooks are bypassed; the zypper commit
  plugin `imac-kernel-post-zypp` does the set_os patch, ESP prune and amdgpu
  build. See `docs/kernel-updates.md`.
- ESP (`/boot/efi`) is **197M total, ~100M free** right now. It holds one kernel
  (~17M), one initramfs (~78M) and the BLS entry; a second pair does not fit.
- A kernel update needs roughly **120M** free; a non-kernel update ~45M.
- Several old snapper BLS entries can be pruned to make room. They are
  regenerable metadata and `scripts/imac-update` prunes them automatically,
  keeping a backup.

Only `kernel-default` is held. `kernel-default-devel` may sit at a different
version and uses no ESP space — a `kernel-default*` glob will match it and
produce a phantom "extra kernel" warning.