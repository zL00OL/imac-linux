# Apple BCM4364 Wi-Fi firmware

`brcmfmac4364b2-pcie.bin`, `.clm_blob` and `.txt` are the firmware for the
Broadcom BCM4364 combo chip in this iMac (`14e4:4464`, subsystem `106b:07bf`).

**These are Apple firmware blobs. They are not in linux-firmware and are not
redistributable.** They are kept here only because the NixOS machine has to be
able to load them without network access, and because no distribution packages
them. Do not copy this directory into a public repository.

Without them, `brcmfmac` probes and then fails:

```
brcmf_fw_alloc_request: using brcm/brcmfmac4364b2-pcie for chip BCM4364/3
Direct firmware load for brcm/brcmfmac4364b2-pcie.bin failed with error -2
```

NetworkManager then has no Wi-Fi interface at all.

## Where they came from

They were copied from the working openSUSE install, where they sit in
`/lib/firmware/updates/brcm/` — the `updates/` directory outranks the kernel's
own firmware directory and belongs to no rpm package, which is why
`rpm -qf` says "not owned by any package".

```bash
cp /lib/firmware/updates/brcm/brcmfmac4364b2-pcie.{bin,clm_blob,txt} \
   firmware/brcm/
```

On Arch the equivalent is the `apple-bcm-firmware` package from `arch-mact2`.
The `.txt` file must match the card's subsystem id; the one here contains
`boardtype=0x07bf`, which is this machine.

## Checksums

```
d19ddede506de115cf3794d9313910b1843f91727494a06810b64697565455d2  brcmfmac4364b2-pcie.bin
d51f090d2b93d689f810abc5f9f48226f790e592fe308b845c8644208039830e  brcmfmac4364b2-pcie.clm_blob
ecd38cf8511a5bf5df53f077d6a08cf3bdaf2fd14ee088bc21930db61704625e  brcmfmac4364b2-pcie.txt
```

`nixos/imac.nix` installs them through `hardware.firmware` as
`$out/lib/firmware/brcm/…`, which NixOS links into the kernel's
`/run/current-system/firmware` search path.
