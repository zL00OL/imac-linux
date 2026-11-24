# kernel-install hooks and the sdbootutil fallback

`kernel-install` runs these in filename order after a kernel is installed,
**but only when `sdbootutil` is not managing the bootloader.** On openSUSE
2026-10+, `sdbootutil add-kernel` is called directly by the kernel rpm and the
whole `/etc/kernel/install.d` directory is skipped (see
`docs/kernel-updates.md`). The `imac-kernel-post-zypp` zypper commit plugin is
what runs the same steps in that case.

| File | Why |
|---|---|
| `96-imac-setos.install` | Patches the new kernel's `set_os` model list and writes the single boot entry. Without it a kernel install silently costs the iGPU. |
| `97-esp-prune.install` | The ESP is 197 MiB and holds **one** kernel+initrd pair (~95 MiB). This drops the superseded version, last. |
| `45-amdgpu-5k.install` | Starts the detached patched-`amdgpu` build for the new kernel. |
| `01-xbootldr-layout.install` | **Not installed.** It points `kernel-install` at the XBOOTLDR, but this systemd-boot reads only the ESP. Kept in the repo only for a loader that actually searches the XBOOTLDR. |
| `imac-kernel-post-zypp` | Zypper commit plugin installed to `/usr/lib/zypp/plugins/commit/`; calls `/usr/local/libexec/imac-kernel-post` at `COMMITEND`. |

Install everything with the supported installer, not by hand:

```bash
sudo ./install.sh
```

`96-imac-setos.install` previously called `imac-setos-install` with no
arguments. `kernel-install` passes the kernel version as `$2`, and
`imac-setos-install` does not use `uname -r` (the old kernel is still running),
so the hook printed "no kver given" and did nothing. It now passes `"$2"`. The
old comment also claimed it ran after `97-`; `96-` runs **before** `97-`, which
is the intended order below.

## Order is load-bearing

```
90-loaderentry   writes the stock kernel, initrd and stock entry
96-imac-setos    patches the kernel, writes aaa-igpu-setos.conf, parks the stock entry
97-esp-prune     drops the previous version's files
```

Two mistakes here were made and fixed; both are easy to reintroduce:

- **Prune must run last.** An earlier `95-` hook deleted the old pair while the
  new initrd was still being written, and the new copy hit `ENOSPC` mid-write.
- **The entry must not reuse the previous entry's paths.** Doing so left it
  pointing at the version the prune had just deleted, so the prune removed the
  entry that had just been written. It now always points at the version it just
  patched.

## Why the kernel is patched in place

An earlier version copied the stock kernel to `linux-setos` and kept both. That
does not fit: stock + setos + a new install needs ~190 MiB of a 197 MiB ESP, and
in testing `linux-setos` was truncated to 8 MiB. The ESP now carries only the
patched image, and the stock kernel lives on the XBOOTLDR (3.6 GiB, no pressure).

See `docs/igpu-and-quicksync.md` for why the stock entry is parked rather than
left in place.
