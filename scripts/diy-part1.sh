#!/usr/bin/env bash
# ==============================================================================
# diy-part1.sh - Feeds 更新前执行（添加第三方软件源与克隆外部插件源码）
# 运行目录：ImmortalWrt 源码根目录 (openwrt/)
# ==============================================================================
set -euo pipefail

ENABLE_OAF="${ENABLE_OAF:-true}"

echo ">>> [diy-part1] 添加 Nikki (Mihomo) 官方 Feed 源..."
if ! grep -q "nikkinikki-org/OpenWrt-nikki" feeds.conf.default; then
  echo "src-git nikki https://github.com/nikkinikki-org/OpenWrt-nikki.git;main" >> feeds.conf.default
fi

echo ">>> [diy-part1] 克隆 Aurora 现代主题及配置插件..."
rm -rf package/luci-theme-aurora package/luci-app-aurora-config
git clone --depth=1 https://github.com/eamonxg/luci-theme-aurora.git package/luci-theme-aurora
git clone --depth=1 https://github.com/eamonxg/luci-app-aurora-config.git package/luci-app-aurora-config

if [ "${ENABLE_OAF}" = "true" ]; then
  echo ">>> [diy-part1] 克隆 OpenAppFilter (OAF) 源码（随内核一起编译，固件默认关闭）..."
  rm -rf package/OpenAppFilter
  git clone --depth=1 https://github.com/destan19/OpenAppFilter.git package/OpenAppFilter
else
  echo ">>> [diy-part1] 已按参数跳过 OpenAppFilter (ENABLE_OAF=${ENABLE_OAF})"
fi

echo ">>> [diy-part1] 预拉取 luci-app-dashboard 源码到暂存目录（由 diy-part2 自动校验打包结构）..."
rm -rf /tmp/luci-app-dashboard-src
git clone --depth=1 https://github.com/OppsError404/luci-app-dashboard.git /tmp/luci-app-dashboard-src

echo ">>> [diy-part1] 完成。"
