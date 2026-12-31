{ runCommandLocal }:
runCommandLocal "xiaomi-nabu-ucm2" { } ''
  install -Dm444 ${./ucm2/conf.d/sm8150/Xiaomi-Pad5-nabu-K82.conf} \
    "$out/share/alsa/ucm2/conf.d/sm8150/Xiaomi-Pad5-nabu-K82.conf"
  install -Dm444 ${./ucm2/Xiaomi/nabu/HiFi.conf} \
    "$out/share/alsa/ucm2/Xiaomi/nabu/HiFi.conf"
  install -Dm444 ${./ucm2/Xiaomi/nabu/HiFi-Playback.conf} \
    "$out/share/alsa/ucm2/Xiaomi/nabu/HiFi-Playback.conf"
''
