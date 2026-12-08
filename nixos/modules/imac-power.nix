# Power: this iMac (A2115 / iMac19,1) hard-hangs on resume. Only a power cycle
# recovers it. Until resume is proven on this hardware, sleep is blocked the
# same way the openSUSE install blocks it.
{ pkgs, ... }:

{
  # zram is the primary swap. Prefer it over the small shared swap partition.
  boot.kernel.sysctl."vm.swappiness" = 100;

  # The openSUSE install ignores the power and suspend keys rather than
  # suspending. Note that logind spells this IdleActionSec; the openSUSE file
  # used IdleActionUSec, which logind silently ignores.
  services.logind.settings.Login = {
    HandlePowerKey = "ignore";
    HandleSuspendKey = "ignore";
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
    IdleAction = "ignore";
    IdleActionSec = "0";
  };

  # A held idle/sleep inhibitor is stronger than the logind settings above: it
  # also stops anything that calls systemctl suspend directly, including the
  # desktop's own Power Management panel.
  systemd.services.imac-keep-awake = {
    description = "Hold a sleep inhibitor (this iMac hard-hangs on resume)";
    after = [ "multi-user.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "simple";
      Restart = "always";
      ExecStart = "${pkgs.systemd}/bin/systemd-inhibit --what=idle:sleep --who=imac-keep-awake --why='iMac hard-hangs on resume' ${pkgs.coreutils}/bin/sleep infinity";
    };
  };
}
