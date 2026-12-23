#!/usr/bin/env bash
# ==============================================================================
# check-config.sh - make defconfig 后的编译前快速校验门禁
# 目的：在耗时编译前几分钟就确认所有核心插件已选中、冗余/冲突包已剔除
# 运行目录：ImmortalWrt 源码根目录 (openwrt/)
# ==============================================================================
set -euo pipefail

ENABLE_OAF="${ENABLE_OAF:-true}"
CONFIG_FILE="${1:-.config}"

if [ ! -f "${CONFIG_FILE}" ]; then
  echo "::error::找不到配置文件 ${CONFIG_FILE}"
  exit 1
fi

REQUIRED_PKGS=(
  "CONFIG_TARGET_x86_64=y"
  "CONFIG_PACKAGE_kmod-virtio-net=y"
  "CONFIG_PACKAGE_kmod-virtio-blk=y"
  "CONFIG_PACKAGE_qemu-ga=y"
  "CONFIG_PACKAGE_dnsmasq-full=y"
  "CONFIG_PACKAGE_nikki=y"
  "CONFIG_PACKAGE_luci-app-nikki=y"
  "CONFIG_PACKAGE_vlmcsd=y"
  "CONFIG_PACKAGE_luci-app-vlmcsd=y"
  "CONFIG_PACKAGE_luci-theme-aurora=y"
  "CONFIG_PACKAGE_luci-app-aurora-config=y"
  "CONFIG_PACKAGE_luci-app-dashboard=y"
  "CONFIG_PACKAGE_vnstat2=y"
)

if [ "${ENABLE_OAF}" = "true" ]; then
  REQUIRED_PKGS+=(
    "CONFIG_PACKAGE_kmod-oaf=y"
    "CONFIG_PACKAGE_appfilter=y"
    "CONFIG_PACKAGE_luci-app-oaf=y"
  )
fi

FORBIDDEN_PKGS=(
  "CONFIG_PACKAGE_samba4-server=y"
  "CONFIG_PACKAGE_luci-app-samba4=y"
  "CONFIG_PACKAGE_ksmbd-server=y"
  "CONFIG_PACKAGE_luci-app-ksmbd=y"
  "CONFIG_PACKAGE_luci-app-turboacc=y"
  "CONFIG_PACKAGE_kmod-shortcut-fe=y"
)

MISSING=0
echo "================ [1/2] 核验必选核心组件 ================"
for item in "${REQUIRED_PKGS[@]}"; do
  if grep -qx "${item}" "${CONFIG_FILE}"; then
    echo "  [OK]   ${item}"
  else
    echo "  [FAIL] 缺失必选配置: ${item}"
    MISSING=$((MISSING + 1))
  fi
done

CONFLICT=0
echo "================ [2/2] 核验冗余/冲突组件已剔除 ================"
for item in "${FORBIDDEN_PKGS[@]}"; do
  if grep -qx "${item}" "${CONFIG_FILE}"; then
    echo "  [WARN] 检测到不应启用的包: ${item}"
    CONFLICT=$((CONFLICT + 1))
  else
    echo "  [OK]   已剔除 ${item%=y}"
  fi
done

echo "========================================================"
if [ "${MISSING}" -gt 0 ]; then
  echo "::error::共有 ${MISSING} 项核心包未生效，请检查 Feeds / 仓库结构后再编译！"
  exit 1
fi

if [ "${CONFLICT}" -gt 0 ]; then
  echo "::error::共有 ${CONFLICT} 项冲突或冗余包意外启用，请检查 .config 依赖链！"
  exit 1
fi

echo ">>> 所有预检项全部通过，可以安全开始编译。"
