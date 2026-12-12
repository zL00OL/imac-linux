# Suspend and resume on the iMac19,1

> **Status: `s2idle` resumes cleanly; `deep` (S3) hard-hangs.**
> Verified on the reference hardware — iMac 19,1 / A2115, Radeon Pro 580X,
> patched 7.2.9 `amdgpu` — under NixOS 26.05. The openSUSE reference runs 7.2.8
> with the same six-patch stack; the result is expected to carry over but has
> not been re-tested on the openSUSE install yet.

A normal `deep` suspend leaves the screen off, the fans running, and no way
back except a power cycle. That is the platform's S3 entry/exit path, not the
5K patch stack.

**`s2idle` (suspend-to-idle) works.** The kernel stays in a shallow idle state
instead of cutting power to the SoC, so the failing S3 transition never
happens.

## Result

| `/sys/power/mem_sleep` | Suspend/resume |
|---|---|
| `s2idle` | **VERIFIED** — suspends and resumes on a keypress |
| `deep` | **hard-hang** — power-cycle only |
| `disk` (hibernate) | **UNTESTED** |

## Evidence

Set the state, suspended, and woke it with a keypress:

```bash
echo s2idle | sudo tee /sys/power/mem_sleep
cat /sys/power/mem_sleep          # [s2idle] deep
sudo systemctl suspend
```

The persistent journal recorded a real transition, in order:

```
PM: suspend entry (s2idle)
...
System returned from sleep operation 'suspend'
PM: suspend exit
```

One harmless USB quirk on resume:

```
xhci_hcd 0000:08:00.0: error -19
```

The controller re-enumerates and the keyboard/mouse come back. Wake sources
include `PWRB`, `XHC1` and `XHC2`.

## Make it the default

Pass the kernel parameter:

```
mem_sleep_default=s2idle
```

or write the state at boot (oneshot unit, tmpfiles rule, or an equivalent):

```bash
echo s2idle > /sys/power/mem_sleep
```

Verify after boot:

```bash
cat /sys/power/mem_sleep          # must be [s2idle] deep
```

`/sys/power/state` still lists `freeze mem disk`; `mem_sleep` is the file that
selects which `mem` state is used. On a stock boot the default is `deep`
(`s2idle [deep]` means s2idle is available but deep is selected), which is why
a plain `systemctl suspend` hangs unless the default is changed.

## Interaction with the keep-awake inhibitor

The old workaround kept the machine awake with a `systemd-inhibit`. It is no
longer needed for a deliberate suspend — use `s2idle` instead. The inhibitor is
also a footgun because `--what=idle:sleep:shutdown` blocks reboot as well; see
[recovery.md](recovery.md#a-keep-awake-inhibitor-can-silently-block-rebooting).

## Power draw

`s2idle` draws more than S3 because the platform is not fully powered down. On
this machine it is the only state that resumes, so that is the correct
trade-off. Use suspend for short absences and power off for a full shutdown.

## Related

- [reference-system.md](reference-system.md) — the exact machine and kernel
- [recovery.md](recovery.md#a-keep-awake-inhibitor-can-silently-block-rebooting) — the inhibitor footgun
- [kernel-updates.md](kernel-updates.md) — rebuilding the patched module after a kernel bump
