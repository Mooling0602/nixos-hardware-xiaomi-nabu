{ lib, buildLinux, ... }@args:
let
  version = "7.4.0";
  rev = "429a668ef3e9f93d0f482ddc62ffb33f5b238635";
  kernel = buildLinux (
    args
    // {
      inherit version;
      pname = "linux-nabu";
      src = fetchGit {
        url = "https://github.com/Kumar-Jy/linux.git";
        ref = "nabu/7.4.y";
        inherit rev;
        shallow = true;
      };
      extraPassthru.nabuRevision = rev;

      # Use the board defconfig alone: sm8150.config changes both the
      # release suffix and whether the display stack needs initrd modules.
      defconfig = "nabu_defconfig";
      enableCommonConfig = false;
      autoModules = false;
      ignoreConfigErrors = false;
      target = "Image";
      buildDTBs = true;
      modDirVersion = "${version}-krjy";
      extraMakeFlags = [ "LOCALVERSION=" ];

      structuredExtraConfig = with lib.kernel; {
        # Request Rust explicitly so buildLinux includes the Binder toolchain.
        RUST = yes;
        ANDROID_BINDER_IPC_RUST = yes;
        LOCALVERSION = freeform "-krjy";
        LOCALVERSION_AUTO = no;
        EFI = yes;
        EFI_STUB = yes;
        BLK_DEV_INITRD = yes;
        RD_ZSTD = yes;
        FW_LOADER_COMPRESS_ZSTD = yes;
        MODULES = yes;
        DEVTMPFS = yes;
        CGROUPS = yes;
        TMPFS = yes;

        ARCH_QCOM = yes;
        SM_GCC_8150 = yes;
        PINCTRL_SM8150 = yes;
        INTERCONNECT_QCOM_SM8150 = yes;
        SCSI = yes;
        BLK_DEV_SD = yes;
        SCSI_UFSHCD = yes;
        SCSI_UFSHCD_PLATFORM = yes;
        SCSI_UFS_QCOM = yes;
        PHY_QCOM_QMP_UFS = yes;
        EXT4_FS = yes;

        # NixOS requests ext2 alongside ext4, and the systemd initrd can
        # request both TPM transports. Do not disable TPM policy on the host.
        EXT2_FS = module;
        AUTOFS_FS = yes;
        EFIVAR_FS = yes;
        TCG_TPM = yes;
        TCG_TIS = module;
        TCG_CRB = module;

        SM_DISPCC_8250 = yes; # Covers SM8150 too.
        I2C_QCOM_GENI = yes;
        DRM_MSM = yes;
        DRM_MSM_DPU = yes;
        DRM_MSM_DSI = yes;
        DRM_PANEL_NOVATEK_NT36523 = yes;
        BACKLIGHT_KTZ8866 = yes;
        DRM_FBDEV_EMULATION = yes;
        FRAMEBUFFER_CONSOLE = yes;
        SPI_QCOM_GENI = module;
        TOUCHSCREEN_NT36523_SPI = module;

        # SM8150 remote processors, WCN3990 and the Bluetooth UART.
        QRTR = yes;
        QRTR_SMD = yes;
        QCOM_RMTFS_MEM = yes;
        QCOM_PD_MAPPER = yes;
        QCOM_Q6V5_PAS = module;
        QCOM_Q6V5_MSS = module;
        MODULE_UNLOAD = yes;
        ATH10K = module;
        ATH10K_SNOC = module;
        # iwd needs HMAC(MD5) via AF_ALG, not just the MD5 library.
        CRYPTO_MD5 = yes;
        BT = module;
        BT_HCIUART = module;
        BT_HCIUART_QCA = yes;

        SND_SOC_SM8150 = module;
        SND_SOC_CS35L41_I2C = module;
        QCOM_FASTRPC = module;
        VIDEO_QCOM_IRIS = module;
        VIDEO_QCOM_CAMSS = module;
        RTC_DRV_PM8XXX = yes;
        USB_DWC3 = yes;
        TYPEC_TCPM = yes;

        # Keep the reverse-path filtering advertised by buildLinux.
        NETFILTER_XT_MATCH_PKTTYPE = module;
        IP_NF_MATCH_RPFILTER = module;
        IP6_NF_MATCH_RPFILTER = module;
      };

      extraMeta = {
        branch = "7.4";
        description = "Linux for Xiaomi Pad 5 (nabu), Kumar-Jy device tree";
        platforms = [ "aarch64-linux" ];
      };
    }
  );
in
kernel.overrideAttrs (prev: {
  postInstall = (prev.postInstall or "") + ''
    test -s "$out/dtbs/qcom/sm8150-xiaomi-nabu.dtb" || {
      echo "Missing Xiaomi Pad 5 DTB" >&2
      exit 1
    }

    # Keep the upstream terms with each independently downloadable output.
    for output in "$out" "$modules"; do
      notices="$output/share/licenses/linux-nabu"
      mkdir -p "$notices"
      cp -R "$src/COPYING" "$src/LICENSES" "$notices/"
    done
  '';
})
