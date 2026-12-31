# ImmortalWrt 25.12.2 定制固件（x86_64 / PVE）

<!-- BUILD-INFO:START -->
> **最近一次编译**：`v25.12.3-20261231-1705-2f07a35`（2027-01-01 01:05:59 CST）
> - 源码版本：`v25.12.3` ｜ 构建提交：`2f07a35`
> - 推荐产物：`ext4-combined-efi.img.gz`
> - Release：[查看发布页](https://github.com/Craveyou/immortalwrt-build/releases/tag/v25.12.3-20261231-1705-2f07a35)
<!-- BUILD-INFO:END -->

> 每次编译成功后，`Build ImmortalWrt` 工作流会自动更新上面的编译信息、发布页 Release Notes，并把 README 的变更提交回 `main`。

## 仓库文件

| 文件 | 作用 |
|---|---|
| `.config` | x86_64 编译配置（rootfs 2048 MB；主路由用，含第三方插件选择） |
| `feeds.conf.default` | ImmortalWrt `v25.12.2` 对应的 feeds（锁定 commit，避免上游漂移） |
| `diy.sh` | 编译前注入：第三方插件源码、`uci-defaults` 首启脚本（LAN IP、fullcone、禁冲突服务、OAF、SmartDNS UI、upstream-check） |
| `.github/workflows/build.yml` | 编译固件并发布 Release，自动更新 README 与 Release Notes |
| `.github/workflows/upstream-watch.yml` | 每天检查 ImmortalWrt 新稳定版，有更新开 Issue |
| `.github/workflows/plugin-watch.yml` | 每周检查第三方插件上游版本，有变化开 Issue |
| `openwrt/upstream-check.sh` | 路由器端上游检查脚本（随固件打包，推送 Server酱 / 更新 `/etc/upstream-check`） |

## 系统默认值（全新安装首次启动自动配置）

- **LAN**：`192.168.111.1/24`，DHCP 池 `192.168.111.100–249`；WAN 默认 DHCP，刷后按需改为 PPPoE
- **NAT1**：`fullcone=1`、`fullcone6=0`、`flow_offloading=0`、`flow_offloading_hw=0`（OAF / Bandix 需要走慢路径）
- **根分区**：2048 MB（`ROOTFS_PARTSIZE=2048`）
- **服务默认状态**：全新安装时仅 OAF（`appfilter`）启用；AdGuardHome、SmartDNS、OpenClash、Lucky、miniupnpd 默认禁用，按需在 LuCI 启用
  - **保留配置升级时按保存的配置校准**：配置里已启用的服务（如 AdGuardHome / SmartDNS / Lucky）会自动保留/补建开机链接并启动；未启用的保持禁用。Lucky 核心不随固件也不进备份，但 `enabled=1` 时开机脚本会自动触发核心下载（或在 LuCI 里手动选版下载）
  - 启用 AdGuardHome 时务必选大写 `AdGuardHome`（kenzok78 界面实际使用的 init）；小写 `adguardhome` 是官方核心包自带的 init（只用它的 `/usr/bin/AdGuardHome` 二进制），脚本会永远禁用它
  - `sysupgrade -b` 不包含 `/etc/rc.d`，但升级备份会自动附带 `/etc/uci-defaults/10_disable_services`（记录升级前已禁用的服务），新固件启动时再由 `98-disable-conflicts` 按配置校准，无需手工 `enable`
- **SmartDNS 仪表盘**：`ui=1`、`ui_port=6080`、`ui_data_dir=/etc/smartdns-ui`（持久化目录，重启不丢密码/配置）
- 首次启动自检日志：`/tmp/oaf-diag.log`（后台等 appfilter 启动后生成）

## 固件内已装插件

| 插件 | 来源 | 说明 |
|---|---|---|
| OpenClash | vernesong（`diy.sh` clone） | 仅界面，Mihomo 内核在 LuCI「版本更新」下载 |
| AdGuard Home | kenzok78 界面 + immortalwrt/packages 核心 | 配置 `/etc/AdGuardHome.yaml`、目录 `/etc/AdGuardHome` |
| SmartDNS 48.5-r1 + LuCI | 核心/仪表盘覆盖自 immortalwrt/packages（固定 48.5-r1；r2 的 Makefile 已改用新版 build 系统 Rust 集成，25.12.2 基座不兼容），界面来自 pymumu | 另含官方独立仪表盘 `smartdns-ui`（端口 6080，默认 `admin/password`，数据库 `/etc/smartdns-ui`） |
| OpenAppFilter v7.0.3 | destan19（`appfilter` + `kmod-oaf` + `luci-app-oaf`） | 后端 ubus 对象 `fwx`，配置 `/etc/config/fwx`；已移除旧 feed 包避免版本混装 |
| Lucky 管理插件 | whzhni1（`diy.sh` clone） | 仅界面；核心运行时自动下载，也可在 LuCI 手动选版 |
| RustDesk Server | immortalwrt/packages（hbbs + hbbr） | 密钥在 `/etc/rustdesk-server/` |
| Bandix | timsaya（核心 + 界面） | 流量统计 |
| Argon 主题 | jerrykuku `v3.2.3` | 主题内置配置 |
| 其他 | 官方 feed | UPnP、Arpbind、DiskMan、ttyd、WOL/timewol、autoreboot、attendedsysupgrade、irqbalance 等 |

## 编译

1. Actions → **Build ImmortalWrt** → **Run workflow**（`version` 留空，按仓库 `feeds.conf.default` 锁定的 `v25.12.2` 编译；也可填新版本如 `v25.12.3` 临时覆盖）
2. 编译约 2–4.5 小时（`host/rust` 与 `smartdns-ui` 会从源码编译 LLVM/rustc，较耗时）
3. 成功后自动创建 Release：下载 **`ext4-combined-efi.img.gz`**（PVE/UEFI 用这个）

## 刷机与恢复

1. PVE 先做快照，路由器上 `sysupgrade -b` 备份配置并取回
2. 全新安装：`sysupgrade -n ext4-combined-efi.img.gz`（或 LuCI 刷机时**不勾选**保留配置）
3. 保留配置升级：`sysupgrade ext4-combined-efi.img.gz`
4. 刷完访问 `http://192.168.111.1`，root 首次登录后设置密码
5. 刷后核对：`cat /tmp/oaf-diag.log`、`nft list ruleset | grep fullcone`、`df -h /`

### `sysupgrade -b` 需保留的路径

固件首次启动的 `99-upstream-check` 会自动把以下路径写入 `sysupgrade.conf`：
`/etc/upstream-check.conf`、`/etc/upstream-check.state`、`/etc/AdGuardHome.yaml`、`/etc/AdGuardHome/`、`/etc/smartdns-ui/`、`/etc/rustdesk-server/`、`/etc/oaf/`。

> 注意：Lucky 核心 `/usr/bin/lucky` 运行时下载、不列入保留清单；保留配置升级后配置 `enabled=1` 会自动补建自启链接，开机时由 lucky init 自动下载核心（也可在 LuCI 里手动选版下载）。
>
> 全新安装（`sysupgrade -n`）不走上述自动校准，且备份不含 `/etc/rc.d`；恢复备份后仍需手动执行一次 `for s in AdGuardHome smartdns lucky; do /etc/init.d/$s enable; done`。

## 使用注意

- **OAF 与 OpenClash 不要同时用于同一批设备**：流量被 Clash TUN/TPROXY 接管后 OAF 无法识别应用；且两者都依赖关闭 flow offload
- **DNS 链路只留一个 53 端口**：推荐 `dnsmasq(5353，仅 DHCP/本地域名) → AdGuardHome(53) → SmartDNS(6053)`；SmartDNS 6080 仪表盘首次登录请改密码
- **AdGuard 的 Safe Browsing 建议关闭**：国内访问 `family.adguard-dns.com` 会超时拖慢解析
- **Lucky 核心需后装**：LuCI → 服务 → Lucky → 版本选「万吉版」、镜像源选「官网」→ 检查更新 → 安装
- **RustDesk**：客户端填 ID/中继服务器为路由器 DDNS 域名，Key 为 `/etc/rustdesk-server/id_ed25519.pub` 内容
- **不要全量 `apk upgrade`**：内核模块有 vermagic 校验，且部分包被自定义覆盖，随固件重编升级更稳

## 插件更新方式

- **每次重新 Run workflow 自动拉最新**：Lucky 界面、OpenClash、OAF、kenzok78 AdGuard 界面、pymumu SmartDNS 界面、AdGuardHome 核心、Bandix
- **固定版本**：Argon 主题（`diy.sh` 锁定 `--branch v3.2.3`）、SmartDNS 核心/仪表盘（`build.yml` 固定到 `48.5-r1`：`48.5-r2` 的 Makefile 依赖新版 build 系统 Rust 集成，25.12.2 基座用不了）、ImmortalWrt 本体（改 `version` 或更新 `feeds.conf.default`）
- **运行时下载**：OpenClash 的 Mihomo 内核、Lucky 核心

---

*仓库：<https://github.com/Craveyou/immortalwrt-build>*
