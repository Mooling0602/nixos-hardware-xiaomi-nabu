#!/usr/bin/env bash
# Run from the project root. Inspect existing outputs, never realise them.
set -euo pipefail

result=$(nix eval --offline --option allow-import-from-derivation false --json --file tests/eval.nix)
field() { jq -er "$1" <<<"$result"; }
require_file() {
  if [[ ! -s $1 ]]; then
    echo "Missing or empty in local store: $1" >&2
    exit 1
  fi
  readlink -f "$1"
}

require_file "$(field .kernel)/Image"
require_file "$(field .dtb)"
modinfo -b "$(field .modules)" -k "$(field .modDirVersion)" -F filename \
  ufs_qcom ufshcd_pltfrm ufshcd_core phy_qcom_qmp_ufs scsi_mod sd_mod ext4 msm \
  panel_novatek_nt36523 ktz8866 nt36523_ts \
  rmtfs_mem qrtr qrtr_smd qcom_pd_mapper qcom_q6v5_pas \
  ath10k_snoc ath10k_core btqca snd_soc_cs35l41_i2c

firmware="$(field .firmware)/lib/firmware"
while read -r blob; do
  require_file "$firmware/$blob.zst"
done <<<"$(field '.extraFirmwarePaths[]')"
require_file "$firmware/novatek/novatek_nt36523_fw.bin.zst"
for blob in adsp cdsp modem wlanmdsp venus; do
  require_file "$firmware/qcom/sm8150/xiaomi/nabu/$blob.mbn.zst"
done
for blob in board-2 firmware-5; do
  require_file "$firmware/ath10k/WCN3990/hw1.0/$blob.bin.zst"
done
