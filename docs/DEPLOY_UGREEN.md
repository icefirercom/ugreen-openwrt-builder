# 绿联 DXP6800 Pro 虚拟机部署与运维手册

本手册覆盖从 **GitHub 云编译取包 → 绿联 UGOS Pro 导入运行 → 网络/KMS/Nikki 验收 → 后期启用 OpenAppFilter → 无损在线升级** 的完整操作流程。

---

## 一、绿联 UGOS Pro 宿主机网络准备（关键）

旁路由必须能直接与局域网同网段通信，务必先在绿联宿主机开启 **LinuxBridge 桥接**：

1. 登录绿联云桌面 → **控制面板** → **网络连接** → **网络桥接**。
2. 勾选 **启用虚拟网络桥接**，绑定当前连接主路由（`10.10.10.1`）的物理网口（如 LAN1），点击应用。
3. 打开 **虚拟机** 应用 → **管理** → **网络**，确认虚拟子网模式为 **桥接模式 - LinuxBridge** 并已关联上述桥接网口。

---

## 二、导入固件并创建虚拟机

从你的 GitHub 仓库 **Releases** 页面下载：
- **首选镜像**：`immortalwrt-25.12-ugreen-x86_64-bios.qcow2`

上传到绿联共享文件夹（例如 `/虚拟机镜像/`），然后在 **虚拟机** 应用中点击 **新建 → 导入磁盘镜像**：

| 虚拟机参数 | 推荐配置 | 说明 |
| :--- | :--- | :--- |
| **磁盘镜像** | `*-bios.qcow2` | 已内置 1024MB Rootfs 分区，无需手动扩容 |
| **引导方式** | **BIOS** | 绿联 UGOS Pro 下 BIOS 引导最稳（若选 UEFI 请对应导入 `*-efi.qcow2`） |
| **硬盘总线** | **SATA**（或 VirtIO） | SATA 兼容性最佳；镜像已内置 `virtio-blk`，两者均可正常启动 |
| **CPU 核心** | **2 核** | 旁路由 + Nikki + OAF 绰绰有余 |
| **内存大小** | **1 GB ~ 2 GB** | 推荐 2 GB（开启 Mihomo 规则集 + Dashboard 长期运行游刃有余） |
| **网卡模型** | **VirtIO** | 半虚拟化万兆级性能、最低延迟（镜像已内置 `kmod-virtio-net`） |
| **网络连接** | **桥接模式 (LinuxBridge)** | 绑定第一步创建的虚拟网桥 |
| **随宿主机自启** | **开启** | 确保 NAS 重启后旁路由自动恢复 |

启动虚拟机后等待约 15–30 秒即可完成首次初始化。

---

## 三、首次启动与基础验收清单

### 1. 登录 Web 后台（Vantage 现代控制台）
* 浏览器直接访问：`http://10.10.10.2`
* 默认用户名：`root`，默认密码为空（**请登录后立即在 系统 → 管理权 中设置强密码**）。
* 首次登录即可直接看到 **中文 + Vantage 控制台界面与实时大屏**，支持左侧固定常用页面，按 `Ctrl + K` 或 `/` 可随时唤出快捷命令搜索；进入 **Bandix** 菜单可查看局域网各终端实时上下行网速、单机限速与 DNS 查询记录。

### 2. 验收单臂旁路由与 IPv6 关闭状态
在任意一台电脑或手机上，将网络改为**手动静态 IP**进行测试（不影响全家其他设备）：
* **IP 地址**：`10.10.10.x`（如 `10.10.10.188`，确保未被主路由分配）
* **子网掩码**：`255.255.255.0`
* **默认网关**：`10.10.10.2`
* **首选 DNS**：`10.10.10.2`

验收检查（可在 OpenWrt 后台 **系统 → TTYD 终端** 或 SSH 登录 `root@10.10.10.2` 执行）：
```sh
# 1) 确认 IP 为 10.10.10.2 且无全局 IPv6 地址
ip addr show br-lan

# 2) 确认默认路由指向主路由 10.10.10.1
ip route

# 3) 确认能正常访问外网
curl -I https://www.baidu.com
```

### 3. 验收 KMS 激活服务（1688 端口，无 SRV 自动发现）
在 OpenWrt 终端确认 `vlmcsd` 正在监听 `1688` 端口且未开启自动激活：
```sh
uci show vlmcsd
ss -tlnp | grep 1688
```
在局域网 Windows 电脑（管理员 CMD / PowerShell）手动指定旁路由激活：
```cmd
:: Windows VOL 批量授权版激活
slmgr /skms 10.10.10.2
slmgr /ato
slmgr /xpr

:: Office 2019/2021/2024 VOL 版激活（以 64 位默认路径为例）
cd /d "%ProgramFiles%\Microsoft Office\Office16"
cscript ospp.vbs /sethst:10.10.10.2
cscript ospp.vbs /act
```

---

## 四、Nikki (Mihomo) 配置指南：开箱即用 + 自建/机场混用

本镜像已在出厂时自动完成以下 Nikki 预配置（**无需手动逐项修改**）：
* **离线资源已内置**：`/etc/nikki/run/geoip.metadb`、`geosite.dat` 和 **Zashboard 面板**（`/etc/nikki/run/ui`）均已随镜像打包，首次开机零下载超时；
* **旁路由最佳参数已固化**：纯 `TProxy` 模式、关闭 IPv6 代理与 DNS IPv6、关闭冗余 TUN、开启域名嗅探、开启 Fake-IP 与内网/微软连通过滤、开启绕过大陆 IP、开启每周自动更新 Geo 库、关闭内网 `7890` 认证。

**你只需做 2 步就能跑起来**：
1. 进入 **服务 → Nikki → 配置文件 → 订阅**，添加你的机场订阅（或上传混合 YAML）并点更新；
2. 回到 **插件配置**，选择该配置、勾选 **启用**、点 **保存并应用**，5 秒后即可直接点 **打开面板**（`http://10.10.10.2:9090/ui`）使用 Zashboard！

### 推荐做法：一份本地 YAML 统一编排“自建节点 + 机场订阅”
在 Nikki 的 **配置文件管理** 中新建一份配置（例如 `hybrid.yaml`），采用 **`proxies`（自建节点）+ `proxy-providers`（机场订阅）** 混合结构，兼顾自动更新与自定义掌控：

```yaml
mixed-port: 7890
allow-lan: true
mode: rule
log-level: info
ipv6: false
unified-delay: true
tcp-concurrent: true

dns:
  enable: true
  ipv6: false
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  fake-ip-filter:
    - "*.lan"
    - "*.local"
    - "10.10.10.*"
    - "+.msftconnecttest.com"
    - "+.msftncsi.com"
  default-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  nameserver:
    - https://dns.alidns.com/dns-query
    - https://doh.pub/dns-query

# 1. 手动录入你的自建节点（支持 VLESS-Reality / Hysteria2 / Trojan / AnyTLS 等）
proxies:
  - name: "自建-主力-Reality"
    type: vless
    server: your-vps.example.com
    port: 443
    uuid: 00000000-0000-0000-0000-000000000000
    network: tcp
    tls: true
    udp: true
    flow: xtls-rprx-vision
    servername: www.microsoft.com
    reality-opts:
      public-key: YOUR_PUBLIC_KEY
      short-id: YOUR_SHORT_ID
    client-fingerprint: chrome

  # 进阶玩法（可选）：机场前置中转 -> 自建落地（获取纯净原生 IP，适合 AI / 金融 / 流媒体）
  # - name: "落地-自建纯净IP"
  #   type: vless
  #   server: your-landing-vps.example.com
  #   port: 443
  #   ...
  #   dialer-proxy: "✈️ 机场自动优选"

# 2. 托管机场订阅（自动定时拉取更新，不冲掉你的自建节点）
proxy-providers:
  airport-main:
    type: http
    url: "https://你的机场Clash订阅链接"
    path: ./proxy_providers/airport-main.yaml
    interval: 86400
    health-check:
      enable: true
      url: https://www.gstatic.com/generate_204
      interval: 600

# 3. 策略组编排：自建主力 + 机场备用/分流自由组合
proxy-groups:
  - name: "🚀 节点选择"
    type: select
    proxies:
      - "自建-主力-Reality"
      - "✈️ 机场自动优选"
      - "DIRECT"
    use:
      - airport-main

  - name: "🤖 AI / 精准业务"
    type: select
    proxies:
      - "自建-主力-Reality"
      - "🚀 节点选择"

  - name: "✈️ 机场自动优选"
    type: url-test
    use:
      - airport-main
    url: https://www.gstatic.com/generate_204
    interval: 300
    tolerance: 50

# 4. 规则集（去广告 + 国内外分流，国内走 DIRECT 兼顾速度与后期 OAF 识别）
rule-providers:
  reject:
    type: http
    behavior: domain
    url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/reject.txt"
    path: ./ruleset/reject.yaml
    interval: 86400
  direct:
    type: http
    behavior: domain
    url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/direct.txt"
    path: ./ruleset/direct.yaml
    interval: 86400
  cncidr:
    type: http
    behavior: ipcidr
    url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/cncidr.txt"
    path: ./ruleset/cncidr.yaml
    interval: 86400
  private:
    type: http
    behavior: domain
    url: "https://cdn.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/private.txt"
    path: ./ruleset/private.yaml
    interval: 86400

rules:
  - RULE-SET,private,DIRECT
  - RULE-SET,reject,REJECT
  - DOMAIN-SUFFIX,openai.com,🤖 AI / 精准业务
  - DOMAIN-SUFFIX,anthropic.com,🤖 AI / 精准业务
  - DOMAIN-SUFFIX,claude.ai,🤖 AI / 精准业务
  - DOMAIN-SUFFIX,gemini.google.com,🤖 AI / 精准业务
  - RULE-SET,direct,DIRECT
  - RULE-SET,cncidr,DIRECT,no-resolve
  - GEOIP,LAN,DIRECT,no-resolve
  - GEOIP,CN,DIRECT,no-resolve
  - MATCH,🚀 节点选择
```

> **提示**：如果你平时经常增删自建节点或有多个机场订阅，也可以在绿联 Docker 中部署轻量的 **`Sub-Store`**，在网页端把自建节点和机场订阅聚合转换后，生成一条局域网 URL（如 `http://绿联IP:3001/...`）直接填进 Nikki 订阅页，连手写 YAML 都省了。

---

## 五、后期启用 OpenAppFilter (OAF) 指南

本固件已经随 Linux 6.12 内核完整编入了 `kmod-oaf`、`appfilter` 和 `luci-app-oaf`，且默认处于休眠关闭状态。以后当你需要开启上网行为管理时，无需重刷固件：

1. **开启后台服务与开机自启**（在 SSH 或 TTYD 终端执行）：
   ```sh
   uci set appfilter.global.enable='1'
   uci commit appfilter
   /etc/init.d/appfilter enable
   /etc/init.d/appfilter start

   # 验证内核模块已成功加载
   lsmod | grep oaf
   ```
2. **进入 Web 界面配置**：
   刷新 LuCI 后台 → **服务 → 应用过滤**，即可按设备 MAC、应用分类（抖音、游戏、视频等）和时间段进行规则配置；如果应用列表为空，在界面上传最新的 `feature.cfg` 特征库即可。
3. **与 Nikki 共存注意事项**：
   - 保持防火墙 **软件/硬件流量分载 (Flow Offloading) 为关闭状态**（本固件默认已关闭）；
   - 国内 App（抖音、B 站、国内游戏等）在 Nikki 规则中保持 **直连 (`DIRECT`)**，这样 OAF 在 `br-lan` 上即可精准识别并拦截；
   - 若要拦截海外应用（如 YouTube / TikTok），因为其走加密代理，直接在 Nikki 规则里针对特定源 IP (`SRC-IP-CIDR,10.10.10.x/32`) 配 `REJECT` 效果最好。

---

## 六、后续无损升级固件（保留配置）

未来需要跟进 ImmortalWrt 25.12 安全更新或新版插件时：
1. 进入 GitHub 仓库 → **Actions** → 点击 **Run workflow** 重新触发云编译（有 Ccache 约 15–30 分钟）。
2. 从新生成的 Release 中下载 **`*-bios-sysupgrade.img.gz`**（若虚拟机用 UEFI 引导则下载 `*-efi-sysupgrade.img.gz`）。
3. 进入 OpenWrt 后台 → **系统 → 备份与升级** → **刷写新的固件**，上传 `.img.gz` 并**勾选“保留配置”**即可平滑升级，IP、Nikki 订阅、KMS 和 OAF 策略全部无损保留。
