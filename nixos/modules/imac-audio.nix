# Audio: CS8409 codec, the 2-channel enumeration, and the internal mic.
#
# The openSUSE side needed three separate things for audio to be right; they
# are all expressed here.
{ pkgs, ... }:

let
  # Enable the internal microphone and set the gain the openSUSE measurement
  # settled on (raw 40, no boost). The capture controls are write-only or
  # read-only to users, so this must run as root. Based on the shipped
  # /usr/local/libexec/imac-mic-on.
  micOn = pkgs.writeShellApplication {
    name = "imac-mic-on";
    runtimeInputs = [ pkgs.alsa-utils pkgs.coreutils ];
    text = ''
      CAPTURE_VOL=''${IMAC_MIC_CAPTURE:-40}
      BOOST=''${IMAC_MIC_BOOST:-0}
      DIGITAL=''${IMAC_MIC_DIGITAL:-60}

      C=""
      # The codec can appear after this starts; wait for it instead of failing.
      for _ in $(seq 1 30); do
        for c in 0 1 2 3 4; do
          amixer -c "$c" contents 2>/dev/null \
            | grep -q "Internal Mic Capture Switch" && { C=$c; break; }
        done
        [ -n "$C" ] && break
        sleep 1
      done
      [ -n "$C" ] || { echo "imac-mic-on: no CS8409 codec found after waiting" >&2; exit 1; }

      rc=0
      set_ctl(){
        local name="$1"; shift
        if ! amixer -c "$C" cset name="$name" "$@" >/dev/null 2>&1; then
          echo "imac-mic-on: FAILED to set '$name' to $*" >&2
          rc=1
        fi
      }

      set_ctl "Internal Mic Capture Switch" on
      set_ctl "Internal Mic Capture Volume" "$CAPTURE_VOL,$CAPTURE_VOL"
      set_ctl "Internal Mic Boost Volume" "$BOOST,$BOOST"
      set_ctl "Digital Capture Volume" "$DIGITAL,$DIGITAL"
      set_ctl "Capture Source" 0

      get(){ amixer -c "$C" contents 2>/dev/null \
               | grep -A3 "name='$1'" | grep ': values' | cut -d= -f2; }
      echo "imac-mic-on: card $C"
      printf 'imac-mic-on:   switch=%s capture=%s boost=%s digital=%s\n' \
        "$(get 'Internal Mic Capture Switch')" \
        "$(get 'Internal Mic Capture Volume')" \
        "$(get 'Internal Mic Boost Volume')" \
        "$(get 'Digital Capture Volume')"

      sw=$(get 'Internal Mic Capture Switch'); cv=$(get 'Internal Mic Capture Volume')
      case "$sw" in on,on) ;; *) echo "imac-mic-on: WARNING switch is '$sw'" >&2; rc=1 ;; esac
      [ "$cv" = "$CAPTURE_VOL,$CAPTURE_VOL" ] \
        || { echo "imac-mic-on: WARNING capture volume is '$cv', wanted $CAPTURE_VOL" >&2; rc=1; }
      exit $rc
    '';
  };

in
{
  # Never let the HDA controller bind to a GPU. On this machine the Intel iGPU
  # is hidden, but if it ever appears, snd_hdac_i915_init can defer probe and
  # the CS8409 codec never binds (no speakers, no mic).
  boot.extraModprobeConfig = ''
    options snd_hda_core gpu_bind=0
  '';

  # WirePlumber restores the *saved* profile first. "Analog Surround 4.0"
  # drives the woofer path wrongly; "Analog Stereo Duplex" is the working
  # 2-channel enumeration. Ask for it and rank it first.
  #
  # One file, deliberately: every monitor.alsa.rules entry has to live in the
  # same array. (wireplumber/51-imac-audio-names.conf is the same naming rules
  # for a manual openSUSE install, where no other rules file exists.)
  services.pipewire.wireplumber.configPackages = [
    (pkgs.writeTextDir "share/wireplumber/wireplumber.conf.d/51-imac-audio.conf" ''
      # CS8409 (iMac19,1) internal codec.
      monitor.alsa.rules = [
        {
          # The working profile: 2-channel analog stereo duplex.
          matches = [ { device.name = "alsa_card.pci-0000_00_1f.3" } ]
          actions = {
            update-props = {
              device.profile = "output:analog-stereo+input:analog-stereo"
            }
          }
        }
        {
          # Name the nodes for what they are, not the codec part number. Match
          # on node.name: output and input can share a starting nick.
          matches = [ { node.name = "~alsa_output.pci-0000_00_1f.3" } ]
          actions = {
            update-props = {
              node.nick        = "iMac Audio"
              node.description = "iMac Audio (CS8409)"
            }
          }
        }
        {
          matches = [ { node.name = "~alsa_input.pci-0000_00_1f.3" } ]
          actions = {
            update-props = {
              node.nick        = "iMac Microphone"
              node.description = "iMac Microphone (CS8409)"
            }
          }
        }
      ]

      # If the state is ever reset, ranking must not fall back to surround-40.
      device.profile.priority.rules = [
        {
          matches = [ { device.name = "alsa_card.pci-0000_00_1f.3" } ]
          actions = {
            update-props = {
              priorities = [
                "output:analog-stereo+input:analog-stereo"
                "output:analog-stereo"
                "input:analog-stereo"
                "off"
              ]
            }
          }
        }
      ]
    '')
  ];

  environment.systemPackages = [ micOn ];

  systemd.services.imac-mic-on = {
    description = "Enable the CS8409 internal microphone";
    # Deliberately not ordered before display-manager: this script waits up to
    # 30 s for the codec, and a codec problem must not delay the login screen.
    after = [ "sound.target" "systemd-user-sessions.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${micOn}/bin/imac-mic-on";
    };
  };
}
