# Desktop: the 5K panel makes the greeter tiny at 1x.
#
# This mirrors /etc/sddm.conf.d/{50-greeter-dpi,hidpi}.conf on the reference
# machine. The session itself gets its scale from KWin (seeded by Home Manager
# from kwinoutputconfig.json), so only the greeter is configured here.
{ ... }:

{
  services.displayManager.sddm = {
    enableHidpi = true;
    settings = {
      # Keep the default Wayland shell integration; QT_SCALE_FACTOR=2 turns
      # 5120x2880 into a 2560x1440 logical greeter.
      General.GreeterEnvironment = "QT_WAYLAND_SHELL_INTEGRATION=layer-shell;QT_ENABLE_HIGHDPI_SCALING=1;QT_SCALE_FACTOR=2;QT_FONT_DPI=192";

      Theme = {
        Current = "breeze";
        EnableHiDPI = true;
      };

      Wayland.EnableHiDPI = true;
    };
  };
}
