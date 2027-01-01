# Input: a private flat directory of legally obtained, uncompressed files.
{
  lib,
  runCommand,
  src,
}:
let
  board = "qcom/sm8150/xiaomi/nabu";
  files = [
    "qcom/a630_sqe.fw"
    "qcom/a640_gmu.bin"
    "${board}/a640_zap.mbn"
    "novatek/novatek_nt36523_fw.bin"
  ];
  optional = [
    "${board}/adsp.mbn"
    "${board}/cdsp.mbn"
    "${board}/modem.mbn"
    "${board}/modemuw.jsn"
    "${board}/venus.mbn"
    "${board}/wlanmdsp.mbn"
    "cirrus/cs35l41-dsp1-spk-prot.wmfw"
  ];
in
runCommand "xiaomi-nabu-local-firmware"
  {
    inherit src;
    preferLocalBuild = true;
    allowSubstitutes = false;
    meta.priority = 4; # Prefer the board files over linux-firmware.
  }
  ''
    for path in ${lib.escapeShellArgs files}; do
      install -Dm444 "$src/''${path##*/}" "$out/lib/firmware/$path"
    done
    for path in ${lib.escapeShellArgs optional}; do
      input="$src/''${path##*/}"
      if test -s "$input"; then
        install -Dm444 "$input" "$out/lib/firmware/$path"
      fi
    done
  ''
