# Network: keep the Broadcom link awake.
{ ... }:

{
  # With powersave on, the AP drops the association after a few idle minutes and
  # remote SSH sessions die. The openSUSE file intends this but sets
  # wifi.powersave=3, which in NetworkManager means "enable powersave" (2 is
  # disable). Express the intent directly instead of copying the number.
  networking.networkmanager.wifi.powersave = false;
}
