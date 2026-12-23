# UGREEN DXP6800 Pro 定制纯净旁路由固件（ImmortalWrt 25.12）

专为 **绿联 DXP6800 Pro (UGOS Pro KVM)** 虚拟机打造的极简、纯净、开箱即用型 OpenWrt 旁路由云编译工程。完全剔除文件共享、USB 存储、无线、打印与冲突流加速组件，专注于网络核心能力与类爱快可视化监控体验。

## 架构规格一览

| 维度 | 配置规格 |
| :--- | :--- |
| **源码基底** | `ImmortalWrt openwrt-25.12`（Linux 6.12 / `firewall4` nftables / `apk`） |
| **宿主机环境** | 绿联 DXP6800 Pro（UGOS Pro KVM，内核原生 `VirtIO` + `SATA` / `E1000e` / `qemu-ga`） |
| **网络拓扑** | 主路由 `10.10.10.1` ← 旁路由 `10.10.10.2/24`（单臂 `br-lan` 桥接，手动指定设备接入） |
| **DHCP & IPv6** | 关闭 LAN DHCPv4，彻底禁用局域网 IPv6（关 DHCPv6/RA/`odhcpd`、过滤 AAAA、网卡禁用 IPv6） |
| **代理上网** | **Nikki (`nikkinikki-org/OpenWrt-nikki`)** — 出厂预置纯 `TProxy` / 关 IPv6 / 关 TUN / 嗅探 / Fake-IP 过滤 / 绕过大陆 IP / 免密 7890，并**离线预置 `geoip.metadb`、`geosite.dat` 与 Zashboard 面板** |
| **KMS 激活** | **`vlmcsd` + `luci-app-vlmcsd`** — 开机启用 `1688` 端口，明确关闭 `dnsmasq` SRV 自动发现 |
| **终端监控** | **Bandix (`timsaya/luci-app-bandix`)** — 基于 eBPF 的类爱快终端实时网速、历史流量、单机限速与 DNS 监控（默认监听 `br-lan`） |
| **上网行为管理** | **OpenAppFilter (`destan19/OpenAppFilter`)** — 随内核编译入固件，**默认关闭不自启**，后期零风险一键开启 |
| **界面与大屏** | **`Vantage` (`anothaDev/luci-theme-vantage`)** — 现代控制台主题（左侧可固定侧栏 + `Ctrl+K` 搜索）与自带实时网络大屏 + 全中文 |
| **磁盘分区** | Kernel `64 MB` + Rootfs `1024 MB`，自动产出 `.qcow2`（直接导入绿联）与 `sysupgrade.img.gz` |

## 仓库目录结构

```text
.
├── .github/workflows/build.yml        # GitHub Actions 云编译流水线（含预置 GeoX/Zashboard、Ccache 缓存与 qcow2 转换）
├── config/x86_64.config               # 声明式精简配置（驱动、核心插件与显式裁剪列表）
├── scripts/
│   ├── diy-part1.sh                   # 添加 Nikki 源、拉取 Vantage / Bandix 前端 / OpenAppFilter
│   ├── diy-part2.sh                   # 固化默认 IP、集成 Vantage、封装 Bandix x86_64 与 KMS 冲突去重
│   └── check-config.sh                # 编译前门禁脚本（几分钟内验证核心包、VirtIO 驱动与冗余剔除）
├── files/
│   ├── etc/banner                     # 自定义 SSH 欢迎横幅
│   ├── etc/sysctl.d/99-disable-lan-ipv6.conf  # 禁用业务网口 IPv6（保留 lo 兼容 fw4/Nikki）
│   └── etc/uci-defaults/zz-custom-init        # 首次开机最后执行的自动初始化脚本（网络/Nikki/KMS/Bandix/OAF/Vantage）
└── docs/DEPLOY_UGREEN.md              # 绿联导入、KMS 验证、Nikki 混用配置、Bandix 与后期开启 OAF 手册
```

## 快速开始（3 步云编译）

1. **推送到 GitHub**（公开仓库免费无限额度，本仓库不含任何订阅链接或私钥）：
   ```bash
   git add .
   git commit -m "feat: switch to Vantage + Bandix and pre-bake Nikki defaults + GeoX/Zashboard"
   git push
   ```
2. **触发云编译**：进入 GitHub 仓库 → **Actions** → **Build ImmortalWrt 25.12 (UGREEN DXP6800 Pro)** → 点击 **Run workflow**。
3. **部署或在线升级**：
   * **首次部署**：下载 Release 中的 `*-bios.qcow2`，按 [DEPLOY_UGREEN.md](docs/DEPLOY_UGREEN.md) 导入绿联虚拟机；
   * **从旧版升级**：下载 `*-bios-sysupgrade.img.gz`，在 OpenWrt 后台 **系统 → 备份与升级** 刷写（若想体验本次新增的全部出厂默认设置，可先备份好你的 Nikki 订阅链接，刷写时**取消勾选“保留配置”**让 `zz-custom-init` 完整跑一遍，开机后直接填入订阅勾选启用即可！）。
