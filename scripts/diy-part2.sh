#!/usr/bin/env bash
# ==============================================================================
# diy-part2.sh - Feeds update & install 后执行
# 职责：
#   1. 固化默认 LAN IP (10.10.10.2) 与主机名（恢复出厂也不与 10.10.10.1 冲突）
#   2. 集成 Vantage 现代控制台主题与仪表盘（自动适配 luci.mk 路径）
#   3. 集成 Bandix 后端 (x86_64 官方预编译 Release 封装) 与 luci-app-bandix 前端
#   4. 校验 vlmcsd / luci-app-vlmcsd 并消除潜在的配置文件覆盖冲突
#   5. 写入构建日期标识
# 运行目录：ImmortalWrt 源码根目录 (openwrt/)
# ==============================================================================
set -euo pipefail

LAN_IP="${LAN_IP:-10.10.10.2}"
ROUTER_HOSTNAME="${ROUTER_HOSTNAME:-UGREEN-SideRouter}"
OPENWRT_ROOT="$(pwd)"

# ------------------------------------------------------------------------------
# 通用辅助：从 .ipk 解包出 payload 文件目录（兼容 tar.gz 与 Debian ar 两种格式）
# ------------------------------------------------------------------------------
extract_ipk_payload() {
  local ipk_file="$1"
  local dest_dir="$2"
  local work_dir
  work_dir="$(mktemp -d)"
  mkdir -p "${dest_dir}"

  (
    cd "${work_dir}"
    if ! tar -xzf "${ipk_file}" 2>/dev/null; then
      ar x "${ipk_file}"
    fi
    if [ -f data.tar.gz ]; then
      tar -xzf data.tar.gz -C "${dest_dir}"
    elif [ -f data.tar.xz ]; then
      tar -xJf data.tar.xz -C "${dest_dir}"
    elif [ -f data.tar.zst ]; then
      tar --zstd -xf data.tar.zst -C "${dest_dir}"
    else
      echo "::error::无法解析 ${ipk_file} 中的 data 归档"
      exit 1
    fi
  )
  rm -rf "${work_dir}"
}

# ------------------------------------------------------------------------------
# 1. 修改默认 IP 与主机名
# ------------------------------------------------------------------------------
echo ">>> [diy-part2] 修改 config_generate 默认 IP 为 ${LAN_IP}，主机名为 ${ROUTER_HOSTNAME}..."
if [ -f package/base-files/files/bin/config_generate ]; then
  sed -i "s/192\.168\.1\.1/${LAN_IP}/g" package/base-files/files/bin/config_generate
  sed -i "s/ImmortalWrt/${ROUTER_HOSTNAME}/g" package/base-files/files/bin/config_generate
fi

# ------------------------------------------------------------------------------
# 2. 集成 Vantage 现代控制台主题 + 实时仪表盘 (anothaDev/luci-theme-vantage)
# ------------------------------------------------------------------------------
echo ">>> [diy-part2] 集成 Vantage 主题与仪表盘包..."
rm -rf package/vantage
mkdir -p package/vantage

VANTAGE_SRC="/tmp/vantage-src"
VANTAGE_FOUND=0

# 查找仓库中所有包含 OpenWrt Makefile 的子包（如 luci-theme-vantage / luci-app-vantage / luci-app-vantage-traffic）
while IFS= read -r mkfile; do
  [ -z "${mkfile}" ] && continue
  pkg_dir="$(dirname "${mkfile}")"
  pkg_base="$(basename "${pkg_dir}")"
  # 如果 Makefile 就在仓库根目录，则直接作为 luci-theme-vantage
  if [ "${pkg_dir}" = "${VANTAGE_SRC}" ]; then
    pkg_base="luci-theme-vantage"
  fi
  echo ">>> [diy-part2] 发现 Vantage 子包: ${pkg_base} (${mkfile})"
  cp -a "${pkg_dir}" "package/vantage/${pkg_base}"
  # 统一修正相对 luci.mk 引用路径，避免目录层级变化导致找不到 luci.mk
  sed -i -E 's|include[[:space:]]+(\.\./)+luci\.mk|include $(TOPDIR)/feeds/luci/luci.mk|g' "package/vantage/${pkg_base}/Makefile"
  VANTAGE_FOUND=$((VANTAGE_FOUND + 1))
done < <(find "${VANTAGE_SRC}" -maxdepth 3 -name Makefile -exec grep -lE 'rules\.mk|luci\.mk|BuildPackage' {} + 2>/dev/null)

if [ "${VANTAGE_FOUND}" -eq 0 ]; then
  echo "::error::未在 anothaDev/luci-theme-vantage 中检测到 OpenWrt Makefile，请检查上游仓库结构！"
  exit 1
fi

# ------------------------------------------------------------------------------
# 3. 集成 Bandix 后端 (x86_64 官方预编译 Release) 与 luci-app-bandix 前端
# ------------------------------------------------------------------------------
echo ">>> [diy-part2] 集成 Bandix 后端 (x86_64 预编译包，避免耗时交叉编译 Rust/eBPF)..."
rm -rf package/bandix
mkdir -p package/bandix/files

BANDIX_REL_JSON="$(curl -fsSL https://api.github.com/repos/timsaya/openwrt-bandix/releases/latest)"
BANDIX_TAG="$(printf '%s' "${BANDIX_REL_JSON}" | grep -oE '"tag_name"\s*:\s*"[^"]+"' | head -n 1 | sed -E 's/.*"([^"]+)"/\1/' | sed 's/^v//' || echo "0.3.0")"
BANDIX_VER="${BANDIX_TAG%%-*}"
BANDIX_VER="${BANDIX_VER:-0.3.0}"

# 优先匹配 x86_64 的 .ipk（跨版本解包最通用，再由 25.12 Buildroot 重新封为原生 .apk）
BANDIX_IPK_URL="$(printf '%s' "${BANDIX_REL_JSON}" | grep -oE 'https://github\.com/timsaya/openwrt-bandix/releases/download/[^"]+x86_64[^"]*\.ipk' | head -n 1 || true)"

if [ -z "${BANDIX_IPK_URL}" ]; then
  echo "::error::未在 timsaya/openwrt-bandix 最新 Release 中找到 x86_64 .ipk 安装包！"
  echo ">>> 可用资产列表："
  printf '%s' "${BANDIX_REL_JSON}" | grep -oE 'https://github\.com/timsaya/openwrt-bandix/releases/download/[^"]+' || true
  exit 1
fi

echo ">>> [diy-part2] 下载 Bandix x86_64 后端包: ${BANDIX_IPK_URL}"
TMP_BANDIX_IPK="/tmp/bandix-x86_64.ipk"
curl -fsSL -o "${TMP_BANDIX_IPK}" "${BANDIX_IPK_URL}"
extract_ipk_payload "${TMP_BANDIX_IPK}" "${OPENWRT_ROOT}/package/bandix/files"
rm -f "${TMP_BANDIX_IPK}"

cat > package/bandix/Makefile <<EOF
include \$(TOPDIR)/rules.mk

PKG_NAME:=bandix
PKG_VERSION:=${BANDIX_VER}
PKG_RELEASE:=1
PKG_LICENSE:=MIT

# 禁止 strip 预编译的 Rust+Aya eBPF 二进制，避免破坏内嵌 eBPF 字节码段
STRIP:=:
RSTRIP:=:
PKG_CHECK_FORMAT_SECURITY:=0

include \$(INCLUDE_DIR)/package.mk

define Package/bandix
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Bandix eBPF Network Traffic Monitor Daemon
  DEPENDS:=+kmod-sched-core +kmod-sched-bpf +tc-full
endef

define Package/bandix/description
  Lightweight eBPF-based per-device real-time traffic, rate limit, and DNS monitor for OpenWrt.
endef

define Build/Compile
endef

define Package/bandix/install
	\$(CP) ./files/* \$(1)/
endef

\$(eval \$(call BuildPackage,bandix))
EOF

echo ">>> [diy-part2] 集成 luci-app-bandix 前端..."
rm -rf package/luci-app-bandix
BANDIX_UI_SRC="/tmp/luci-app-bandix-src"
BANDIX_UI_MK=""

if [ -f "${BANDIX_UI_SRC}/Makefile" ] && grep -Eq 'rules\.mk|luci\.mk|BuildPackage' "${BANDIX_UI_SRC}/Makefile"; then
  BANDIX_UI_MK="${BANDIX_UI_SRC}/Makefile"
else
  BANDIX_UI_MK="$(find "${BANDIX_UI_SRC}" -maxdepth 3 -name Makefile -exec grep -lE 'rules\.mk|luci\.mk|BuildPackage' {} + 2>/dev/null | head -n 1 || true)"
fi

if [ -n "${BANDIX_UI_MK}" ]; then
  echo ">>> [diy-part2] 检测到 luci-app-bandix 原生 OpenWrt Makefile: ${BANDIX_UI_MK}"
  cp -a "$(dirname "${BANDIX_UI_MK}")" package/luci-app-bandix
  sed -i -E 's|include[[:space:]]+(\.\./)+luci\.mk|include $(TOPDIR)/feeds/luci/luci.mk|g' package/luci-app-bandix/Makefile
else
  echo ">>> [diy-part2] 从 timsaya/luci-app-bandix 最新 Release 封装标准 OpenWrt 包..."
  mkdir -p package/luci-app-bandix/files
  UI_REL_JSON="$(curl -fsSL https://api.github.com/repos/timsaya/luci-app-bandix/releases/latest)"
  UI_IPK_URL="$(printf '%s' "${UI_REL_JSON}" | grep -oE 'https://github\.com/timsaya/luci-app-bandix/releases/download/[^"]+\.ipk' | grep -v 'i18n' | head -n 1 || true)"
  UI_ZH_URL="$(printf '%s' "${UI_REL_JSON}" | grep -oE 'https://github\.com/timsaya/luci-app-bandix/releases/download/[^"]+zh-cn[^"]*\.ipk' | head -n 1 || true)"

  if [ -z "${UI_IPK_URL}" ]; then
    echo "::error::无法从 timsaya/luci-app-bandix Release 获取前端 .ipk 链接！"
    exit 1
  fi

  echo ">>> [diy-part2] 下载 luci-app-bandix: ${UI_IPK_URL}"
  curl -fsSL -o /tmp/luci-app-bandix.ipk "${UI_IPK_URL}"
  extract_ipk_payload /tmp/luci-app-bandix.ipk "${OPENWRT_ROOT}/package/luci-app-bandix/files"
  rm -f /tmp/luci-app-bandix.ipk

  if [ -n "${UI_ZH_URL}" ]; then
    echo ">>> [diy-part2] 顺手合入中文语言包: ${UI_ZH_URL}"
    curl -fsSL -o /tmp/luci-i18n-bandix.ipk "${UI_ZH_URL}"
    extract_ipk_payload /tmp/luci-i18n-bandix.ipk "${OPENWRT_ROOT}/package/luci-app-bandix/files"
    rm -f /tmp/luci-i18n-bandix.ipk
  fi

  cat > package/luci-app-bandix/Makefile <<EOF
include \$(TOPDIR)/rules.mk

PKG_NAME:=luci-app-bandix
PKG_VERSION:=${BANDIX_VER}
PKG_RELEASE:=1
PKG_LICENSE:=MIT

include \$(INCLUDE_DIR)/package.mk

define Package/luci-app-bandix
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=LuCI Support for Bandix Traffic Monitor
  DEPENDS:=+luci-base +bandix
  PKGARCH:=all
endef

define Build/Compile
endef

define Package/luci-app-bandix/install
	\$(CP) ./files/* \$(1)/
endef

\$(eval \$(call BuildPackage,luci-app-bandix))
EOF
fi

# ------------------------------------------------------------------------------
# 4. 校验 KMS (vlmcsd & luci-app-vlmcsd) 并检查潜在配置覆盖冲突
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
# 5. 校验 OpenAppFilter 存在性并打印包路径
# ------------------------------------------------------------------------------
if [ -d package/OpenAppFilter ]; then
  echo ">>> [diy-part2] 已集成 OpenAppFilter 子包："
  find package/OpenAppFilter -maxdepth 2 -name Makefile -print
fi

# ------------------------------------------------------------------------------
# 6. 写入固件版本定制标识
# ------------------------------------------------------------------------------
BUILD_DATE="$(date +%Y.%m.%d)"
if [ -f package/base-files/files/etc/openwrt_release ]; then
  sed -i "s/DISTRIB_DESCRIPTION='.*'/DISTRIB_DESCRIPTION='ImmortalWrt 25.12 UGREEN-SideRouter (${BUILD_DATE})'/g" package/base-files/files/etc/openwrt_release || true
fi

echo ">>> [diy-part2] 完成。"
