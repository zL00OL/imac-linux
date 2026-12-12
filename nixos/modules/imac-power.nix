# Power: iMac (A2115 / iMac19,1).
#
# Sleep: deep S3 hard-hangs on resume on this machine, but s2idle
# (suspend-to-idle) was verified working on 2026-12-12 — the system logged
# "PM: suspend entry (s2idle)" and "PM: suspend exit" with a clean return.
# `mem_sleep_default=s2idle` is set in imac.nix so the kernel never selects
# deep S3. Sleep is no longer blocked.
{ pkgs, ... }:

{
  # zram is the primary swap. Prefer it over the small shared swap partition.
  boot.kernel.sysctl."vm.swappiness" = 100;

  # Allow sleep: the desktop power menu and `systemctl suspend` both work.
  # The suspend key is enabled; the power key stays ignored so a stray press
  # cannot cut power. A desktop has no lid, so the lid handlers stay inert.
  services.logind.settings.Login = {
    HandlePowerKey = "ignore";
    HandleSuspendKey = "suspend";
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
    IdleAction = "ignore";
    IdleActionSec = "0";
  };

  # Belt-and-suspenders: force s2idle at every boot even if the boot entry
  # predates the `mem_sleep_default=s2idle` kernel parameter. Writing this at
  # runtime has the same effect as the kernel parameter.
  systemd.services.imac-sleep-state = {
    description = "Default to s2idle on the iMac (deep S3 hangs on resume)";
    wantedBy = [ "multi-user.target" ];
    after = [ "sysinit.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.bash}/bin/bash -c 'echo s2idle > /sys/power/mem_sleep'";
    };
  };

  # Keep a pre-suspend dmesg snapshot handy in case s2idle ever regresses.
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "imac-dmesg-pre-suspend" ''
      dmesg > /var/tmp/dmesg-pre-suspend.txt
      echo "dmesg saved to /var/tmp/dmesg-pre-suspend.txt"
    '')
  ];
}
