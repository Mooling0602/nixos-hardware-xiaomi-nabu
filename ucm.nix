{
  runCommandLocal,
  lib,
  manageSpeaker ? false,
}:
let
  speaker = builtins.readFile ./ucm2/Xiaomi/nabu/HiFi-Playback.conf;
  duplex = builtins.readFile ./ucm2/Xiaomi/nabu/HiFi.conf;
  # Apply the ramp before connecting MM1. Leave all amplifier gains alone.
  enable = lib.concatStringsSep "\n        " [
    ''cset "name='BR PCM Soft Ramp' 4ms"''
    ''cset "name='TR PCM Soft Ramp' 4ms"''
    ''cset "name='BL PCM Soft Ramp' 4ms"''
    ''cset "name='TL PCM Soft Ramp' 4ms"''
    ''cset "name='QUAT_TDM_RX_0 Audio Mixer MultiMedia1' 1"''
  ];
  disable = ''cset "name='QUAT_TDM_RX_0 Audio Mixer MultiMedia1' 0"'';
  playback = ''
    Include.playback.File "/Xiaomi/nabu/Speaker.conf"
    SectionVerb {
        EnableSequence [
            ${enable}
        ]
        DisableSequence [
            ${disable}
        ]
    }
  '';
  profiles =
    if manageSpeaker then
      {
        "Speaker.conf" = speaker;
        "HiFi-Playback.conf" = playback;
        "HiFi.conf" =
          builtins.replaceStrings
            [ "/nabu/HiFi-Playback.conf" "# @speaker-on@" "# @speaker-off@" ]
            [ "/nabu/Speaker.conf" enable disable ]
            duplex;
      }
    else
      {
        "HiFi-Playback.conf" = speaker;
        "HiFi.conf" = duplex;
      };
in
runCommandLocal "xiaomi-nabu-ucm2" { passthru = { inherit profiles; }; } ''
  install -Dm444 ${./ucm2/conf.d/sm8150/Xiaomi-Pad5-nabu-K82.conf} \
    "$out/share/alsa/ucm2/conf.d/sm8150/Xiaomi-Pad5-nabu-K82.conf"
  mkdir -p "$out/share/alsa/ucm2/Xiaomi/nabu"
  ${lib.concatMapStrings (name: ''
    printf '%s' ${lib.escapeShellArg profiles.${name}} > "$out/share/alsa/ucm2/Xiaomi/nabu/${name}"
  '') (builtins.attrNames profiles)}
''
