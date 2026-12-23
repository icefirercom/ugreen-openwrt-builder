#!/usr/bin/env bash
# ==============================================================================
# diy-part2.sh - Feeds update & install 后执行
# 职责：
#   1. 固化默认 LAN IP (10.10.10.2) 与主机名（恢复出厂也不与 10.10.10.1 冲突）
#   2. 校验并适配 luci-app-dashboard（原生 OpenWrt Makefile 或 Release 封装双兜底）
#   3. 校验 vlmcsd / luci-app-vlmcsd 并消除潜在的配置文件覆盖冲突
#   4. 写入构建日期标识
# 运行目录：ImmortalWrt 源码根目录 (openwrt/)
# ==============================================================================
set -euo pipefail

LAN_IP="${LAN_IP:-10.10.10.2}"
ROUTER_HOSTNAME="${ROUTER_HOSTNAME:-UGREEN-SideRouter}"

# ------------------------------------------------------------------------------
# 1. 修改默认 IP、主机名与默认语言
# ------------------------------------------------------------------------------
echo ">>> [diy-part2] 修改 config_generate 默认 IP 为 ${LAN_IP}，主机名为 ${ROUTER_HOSTNAME}..."
if [ -f package/base-files/files/bin/config_generate ]; then
  sed -i "s/192\.168\.1\.1/${LAN_IP}/g" package/base-files/files/bin/config_generate
  sed -i "s/ImmortalWrt/${ROUTER_HOSTNAME}/g" package/base-files/files/bin/config_generate
fi

# ------------------------------------------------------------------------------
# 2. 适配 luci-app-dashboard（自动检测是否为原生 OpenWrt Buildroot Makefile）
# ------------------------------------------------------------------------------
echo ">>> [diy-part2] 校验并集成 luci-app-dashboard..."
rm -rf package/luci-app-dashboard

DASH_SRC="/tmp/luci-app-dashboard-src"
DASH_MAKEFILE=""

if [ -f "${DASH_SRC}/Makefile" ] && grep -Eq 'rules\.mk|luci\.mk|BuildPackage' "${DASH_SRC}/Makefile"; then
  DASH_MAKEFILE="${DASH_SRC}/Makefile"
else
  # 检查是否存在子目录包含 OpenWrt Makefile
  FOUND_MK="$(find "${DASH_SRC}" -maxdepth 3 -name Makefile -exec grep -lE 'rules\.mk|luci\.mk|BuildPackage' {} + 2>/dev/null | head -n 1 || true)"
  if [ -n "${FOUND_MK}" ]; then
    DASH_MAKEFILE="${FOUND_MK}"
  fi
fi

if [ -n "${DASH_MAKEFILE}" ]; then
  DASH_DIR="$(dirname "${DASH_MAKEFILE}")"
  echo ">>> [diy-part2] 检测到原生 OpenWrt Makefile: ${DASH_MAKEFILE}"
  cp -a "${DASH_DIR}" package/luci-app-dashboard
else
  echo ">>> [diy-part2] 未检测到 buildroot Makefile，自动从最新 Release 封装为标准 OpenWrt 包..."
  mkdir -p package/luci-app-dashboard/files
  TMP_WORK="/tmp/luci-app-dashboard-pkg"
  rm -rf "${TMP_WORK}"
  mkdir -p "${TMP_WORK}"

  # 获取最新 Release 中的无架构 .ipk 包（纯前端/脚本文件，便于在任意架构标准解包封装为 25.12 原生 apk）
  RELEASE_JSON="$(curl -fsSL https://api.github.com/repos/OppsError404/luci-app-dashboard/releases/latest)"
  IPK_URL="$(printf '%s' "${RELEASE_JSON}" | grep -oE 'https://github\.com/OppsError404/luci-app-dashboard/releases/download/[^"]+\.ipk' | head -n 1 || true)"
  REL_TAG="$(printf '%s' "${RELEASE_JSON}" | grep -oE '"tag_name"\s*:\s*"[^"]+"' | head -n 1 | sed -E 's/.*"([^"]+)"/\1/' | sed 's/^v//' || echo "2.0.0")"
  PKG_VER="${REL_TAG%%-*}"
  PKG_VER="${PKG_VER:-2.0.0}"

  if [ -z "${IPK_URL}" ]; then
    echo "::error::无法从 OppsError404/luci-app-dashboard Release 获取安装包链接"
    exit 1
  fi

  echo ">>> [diy-part2] 下载官方发布包: ${IPK_URL}"
  curl -fsSL -o "${TMP_WORK}/dashboard.ipk" "${IPK_URL}"

  # ipk 可能是 tar.gz 格式或 Debian ar 格式，两种均兼容解包
  OPENWRT_ROOT="$(pwd)"
  (
    cd "${TMP_WORK}"
    if ! tar -xzf dashboard.ipk 2>/dev/null; then
      ar x dashboard.ipk
    fi
    if [ -f data.tar.gz ]; then
      tar -xzf data.tar.gz -C "${OPENWRT_ROOT}/package/luci-app-dashboard/files"
    elif [ -f data.tar.xz ]; then
      tar -xJf data.tar.xz -C "${OPENWRT_ROOT}/package/luci-app-dashboard/files"
    elif [ -f data.tar.zst ]; then
      tar --zstd -xf data.tar.zst -C "${OPENWRT_ROOT}/package/luci-app-dashboard/files"
    else
      echo "::error::无法解析 luci-app-dashboard.ipk 中的 data 归档"
      exit 1
    fi
  )

  cat > package/luci-app-dashboard/Makefile <<EOF
include \$(TOPDIR)/rules.mk

PKG_NAME:=luci-app-dashboard
PKG_VERSION:=${PKG_VER}
PKG_RELEASE:=1
PKG_LICENSE:=MIT

include \$(INCLUDE_DIR)/package.mk

define Package/luci-app-dashboard
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=LuCI Realtime System Monitoring Dashboard
  DEPENDS:=+luci-base +curl +vnstat2
  PKGARCH:=all
endef

define Package/luci-app-dashboard/description
  Realtime system monitoring dashboard and vnStat traffic manager for OpenWrt LuCI.
endef

define Build/Compile
endef

define Package/luci-app-dashboard/install
	\$(CP) ./files/* \$(1)/
endef

\$(eval \$(call BuildPackage,luci-app-dashboard))
EOF
  rm -rf "${TMP_WORK}"
fi

# ------------------------------------------------------------------------------
# 3. 校验 KMS (vlmcsd & luci-app-vlmcsd) 并检查潜在配置覆盖冲突
# ------------------------------------------------------------------------------
echo ">>> [diy-part2] 校验 vlmcsd 与 luci-app-vlmcsd 软件包状态..."
if [ -z "$(find feeds package -maxdepth 4 -path '*/vlmcsd/Makefile' 2>/dev/null | head -n 1 || true)" ]; then
  echo ">>> [diy-part2] 官方 packages feed 未发现 vlmcsd，自动从 cokebar 源补齐..."
  git clone --depth=1 https://github.com/cokebar/openwrt-vlmcsd.git package/vlmcsd
fi
if [ -z "$(find feeds package -maxdepth 4 -path '*/luci-app-vlmcsd/Makefile' 2>/dev/null | head -n 1 || true)" ]; then
  echo ">>> [diy-part2] 官方 luci feed 未发现 luci-app-vlmcsd，自动从 cokebar 源补齐..."
  git clone --depth=1 https://github.com/cokebar/luci-app-vlmcsd.git package/luci-app-vlmcsd
fi

# 检查是否存在两个包同时安装 /etc/config/vlmcsd 导致 25.12 apk 打包冲突
VLMCSD_PKG_MK="$(find feeds package -maxdepth 4 -path '*/vlmcsd/Makefile' 2>/dev/null | head -n 1 || true)"
LUCI_VLMCSD_MK="$(find feeds package -maxdepth 4 -path '*/luci-app-vlmcsd/Makefile' 2>/dev/null | head -n 1 || true)"
echo ">>> [diy-part2] vlmcsd Makefile: ${VLMCSD_PKG_MK:-NOT_FOUND}"
echo ">>> [diy-part2] luci-app-vlmcsd Makefile: ${LUCI_VLMCSD_MK:-NOT_FOUND}"

if [ -n "${VLMCSD_PKG_MK}" ] && [ -n "${LUCI_VLMCSD_MK}" ]; then
  VLMCSD_DIR="$(dirname "${VLMCSD_PKG_MK}")"
  LUCI_VLMCSD_DIR="$(dirname "${LUCI_VLMCSD_MK}")"
  if [ -f "${VLMCSD_DIR}/files/vlmcsd.config" ] && [ -f "${LUCI_VLMCSD_DIR}/root/etc/config/vlmcsd" ]; then
    echo ">>> [diy-part2] 检测到 vlmcsd 与 luci-app-vlmcsd 重复包含 /etc/config/vlmcsd，自动去重..."
    rm -f "${LUCI_VLMCSD_DIR}/root/etc/config/vlmcsd"
  fi
fi

# ------------------------------------------------------------------------------
# 4. 校验 OpenAppFilter 存在性并打印包路径
# ------------------------------------------------------------------------------
if [ -d package/OpenAppFilter ]; then
  echo ">>> [diy-part2] 已集成 OpenAppFilter 子包："
  find package/OpenAppFilter -maxdepth 2 -name Makefile -print
fi

# ------------------------------------------------------------------------------
# 5. 写入固件版本定制标识
# ------------------------------------------------------------------------------
BUILD_DATE="$(date +%Y.%m.%d)"
if [ -f package/base-files/files/etc/openwrt_release ]; then
  sed -i "s/DISTRIB_DESCRIPTION='.*'/DISTRIB_DESCRIPTION='ImmortalWrt 25.12 UGREEN-SideRouter (${BUILD_DATE})'/g" package/base-files/files/etc/openwrt_release || true
fi

echo ">>> [diy-part2] 完成。"
