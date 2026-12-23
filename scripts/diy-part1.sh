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

echo ">>> [diy-part1] 预拉取 Vantage 现代控制台主题与仪表盘源码..."
rm -rf /tmp/vantage-src
git clone --depth=1 https://github.com/anothaDev/luci-theme-vantage.git /tmp/vantage-src

echo ">>> [diy-part1] 预拉取 Bandix 前端 LuCI 源码（后端 x86_64 二进制在 diy-part2 从官方 Release 集成）..."
rm -rf /tmp/luci-app-bandix-src
git clone --depth=1 https://github.com/timsaya/luci-app-bandix.git /tmp/luci-app-bandix-src

if [ "${ENABLE_OAF}" = "true" ]; then
  echo ">>> [diy-part1] 克隆 OpenAppFilter (OAF) 源码（随内核一起编译，固件默认关闭）..."
  rm -rf package/OpenAppFilter
  git clone --depth=1 https://github.com/destan19/OpenAppFilter.git package/OpenAppFilter
else
  echo ">>> [diy-part1] 已按参数跳过 OpenAppFilter (ENABLE_OAF=${ENABLE_OAF})"
fi

echo ">>> [diy-part1] 完成。"
