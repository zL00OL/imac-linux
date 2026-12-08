# Bluetooth: the BCM4364 combo attaches its Bluetooth half over UART, not USB.
#
# On openSUSE this needed four separate settings; they are all here. The one
# that is visibly different is the late load of hci_uart: openSUSE blacklists
# the module and loads it from a unit ordered after Plymouth so the hci_uart_bcm
# ACPI GPIO warnings do not flash on the console. NixOS does not run Plymouth,
# so the module is simply loaded at boot instead.
{ pkgs, ... }:

{
  # ControllerMode=bredr matches the openSUSE install. The BCM4364 combo is
  # unreliable when classic and LE are driven at the same time; AirPods (A2DP)
  # and every device paired on the reference machine are classic.
  hardware.bluetooth.settings = {
    General.ControllerMode = "bredr";
    Policy.ClassicBondedOnly = false;
  };

  boot.kernelModules = [ "hci_uart" "btbcm" ];

  # disable_ertm=Y works around ERTM retransmission stalls with this chip.
  # The hid_microsoft option stops it trying to run a firmware update over the
  # razer/hid devices, which fails and spams the log.
  boot.extraModprobeConfig = ''
    options bluetooth disable_ertm=Y
    options hid_microsoft disable_firmware_update=y
  '';

  environment.systemPackages = [ pkgs.bluez ];

  # AirPods over the BCM4364: AAC stalls (audio stops while the stream keeps
  # running). Force SBC. Verified on the openSUSE install.
  services.pipewire.wireplumber.configPackages = [
    (pkgs.writeTextDir "share/wireplumber/wireplumber.conf.d/51-imac-bluez.conf" ''
      monitor.bluez.properties = {
        bluez5.codecs = [ sbc ]
      }
    '')
  ];
}
