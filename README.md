# UGREEN DXP6800 Pro 定制纯净旁路由固件（ImmortalWrt 25.12）

专为 **绿联 DXP6800 Pro (UGOS Pro KVM)** 虚拟机打造的极简、纯净、开机即用型 OpenWrt 旁路由云编译工程。完全剔除文件共享、USB 存储、无线、打印与冲突流加速组件，专注于网络核心能力。

## 架构规格一览

| 维度 | 配置规格 |
| :--- | :--- |
| **源码基底** | `ImmortalWrt openwrt-25.12`（Linux 6.12 / `firewall4` nftables / `apk`） |
| **宿主机环境** | 绿联 DXP6800 Pro（UGOS Pro KVM，内置 `VirtIO` / `SATA` / `E1000e` / `qemu-ga`） |
| **网络拓扑** | 主路由 `10.10.10.1` ← 旁路由 `10.10.10.2/24`（单臂 `br-lan` 桥接，手动指定设备接入） |
| **DHCP & IPv6** | 关闭 LAN DHCPv4，彻底禁用局域网 IPv6（关 DHCPv6/RA/`odhcpd`、过滤 AAAA、网卡禁用 IPv6） |
| **代理上网** | **Nikki (`nikkinikki-org/OpenWrt-nikki`)** — Mihomo (Clash Meta) 内核，原生支持自建节点与机场订阅混用 |
| **KMS 激活** | **`vlmcsd` + `luci-app-vlmcsd`** — 开机启用 `1688` 端口，明确关闭 `dnsmasq` SRV 自动发现 |
| **上网行为管理** | **OpenAppFilter (`destan19/OpenAppFilter`)** — 随内核编译入固件，**默认关闭不自启**，后期零风险一键开启 |
| **界面与监控** | **`Aurora`** 现代主题（默认启用，支持 `⌘K` 搜索）+ **`luci-app-dashboard`** 实时监控仪表盘 + 全中文 |
| **磁盘分区** | Kernel `64 MB` + Rootfs `1024 MB`，自动产出 `.qcow2`（直接导入绿联）与 `sysupgrade.img.gz` |

## 仓库目录结构

```text
.
├── .github/workflows/build.yml        # GitHub Actions 云编译流水线（含 Ccache 缓存与 qcow2 自动转换）
├── config/x86_64.config               # 声明式精简配置（含驱动、插件及显式裁剪列表）
├── scripts/
│   ├── diy-part1.sh                   # 添加 Nikki 源、拉取 Aurora / OpenAppFilter / Dashboard
│   ├── diy-part2.sh                   # 固化默认 IP、自动校验 Dashboard 打包与 KMS 冲突去重
│   └── check-config.sh                # 编译前门禁脚本（几分钟内验证核心包选中与冗余包剔除）
├── files/
│   ├── etc/banner                     # 自定义 SSH 欢迎横幅
│   ├── etc/sysctl.d/99-disable-lan-ipv6.conf  # 禁用业务网口 IPv6（保留 lo 兼容 fw4/Nikki）
│   └── etc/uci-defaults/99-custom-init        # 首次开机自动配置脚本（10.10.10.2 / 关DHCP / 关IPv6 / KMS / OAF休眠）
└── docs/DEPLOY_UGREEN.md              # 绿联导入、KMS 验证、Nikki 自建+机场混用及后期开启 OAF 完整手册
```

## 快速开始（3 步云编译）

1. **推送到你的 GitHub 仓库**（建议设为 **Public** 公开仓库，享受免费无限 Actions 编译额度；本仓库不含任何订阅链接或私钥，绝对安全）：
   ```bash
   git init -b main
   git add .
   git commit -m "init: ugreen dxp6800 pro immortalwrt 25.12 builder"
   git remote add origin https://github.com/<你的用户名>/ugreen-openwrt-builder.git
   git push -u origin main
   ```
2. **启动云编译**：
   进入 GitHub 仓库 → **Actions** → 选中 **Build ImmortalWrt 25.12 (UGREEN DXP6800 Pro)** → 点击 **Run workflow**。
   - 首次编译约 40–60 分钟；启用 Ccache 后二次编译约 15–30 分钟。
   - 若前 5 分钟的 **编译前快速门禁检查** 失败，可直接从日志定位具体缺失包名，无需干等。
3. **下载固件并部署到绿联**：
   编译完成后前往仓库 **Releases** 页面下载 `immortalwrt-25.12-ugreen-x86_64-bios.qcow2`，按照 [绿联 DXP6800 Pro 完整部署与运维指南](docs/DEPLOY_UGREEN.md) 导入开机即可。
