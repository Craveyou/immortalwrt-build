# GitHub 编译准备包（ImmortalWrt 25.12.2 / x86_64）

## 这套文件是什么

| 文件 | 作用 |
|---|---|
| `.config` | 编译配置：x86_64 + 用户指定的 22 个插件（包名已逐个核实存在于 25.12.2 官方源） |
| `feeds.conf.default` | 官方 feeds 定义，**锁定 commit**，避免上游漂移导致编译失败 |
| `diy.sh` | 编译前注入：Lucky 第三方插件 + fullcone 开启脚本 + 冲突服务默认禁用脚本 |
| `.github/workflows/build.yml` | GitHub Actions 工作流：拉源码 → 打 fullcone 补丁 → 编译 → 上传固件 |

## 插件策略：全装上，不开

**第 3 版调整**：dae → HomeProxy、docker → dockerman、新增 chrony、删除 vnstat2 + clamav + crowdsec-firewall-bouncer。mwan3 + syncdial 仍不装。冲突插件默认**禁用服务**，需要时手动在 LuCI 启用：

| 插件 | 装了 | 默认状态 | 手动启用方法 |
|---|---|---|---|
| AdGuard Home | ✅ | 关 | LuCI 启用；占 53 端口 |
| SmartDNS | ✅ | 关 | 与 AdGuard 二选一；或改 6053 做其上游 |
| HomeProxy | ✅ | 关 | 代理类，需要时手动启用；配好 DNS 再开 |
| UPnP | ✅ | 关 | fullcone 已覆盖入站，需要时再开 |
| Docker（dockerman） | ✅ | 关 | 引擎 `dockerd` 默认禁用，跑容器前 `/etc/init.d/dockerd enable` |
| Lucky | ✅（第三方注入） | 关（核心未装） | 核心需在 LuCI 手动选版本安装，见下方说明 |
| 其余工具（含 chrony 等） | ✅ | 正常 | — |

> 首次启动脚本 `98-disable-conflicts` 负责禁用上述服务，`99-fullcone` 负责开 NAT1。两者都在 `files/etc/uci-defaults/`，只在首次开机执行一次。

## Lucky 安装说明（无首启自动安装）

固件里只有 **LuCI 管理插件**，**不含 Lucky 核心**。核心需刷机后手动装：

1. LuCI → **服务 → Lucky**
2. 「版本」选 **万吉版(wanji)**，「镜像源」选 **官网(r66666)**
   - ⚠️ GitHub 源只有 ≤3.5.0 的旧版，要 3.8.1+ 必须选官网
3. 点「检查更新」→ 选版本 → 安装

装好后启用服务：`/etc/init.d/lucky enable && /etc/init.d/lucky start`
后台地址 `http://路由器IP:16601`，**默认账号密码都是 666，第一件事改掉**。

插件支持 8 种构建一键切换：标准版 / 万吉版 / Beta / XiaoJV / XiaoJV WAF / 小满 / Lucky Docker / 万吉 Docker。

## 使用步骤（约 5 分钟准备，编译 2-3 小时）

### 1. 建仓库

GitHub 新建一个 **公开仓库**（私有仓库免费额度每月 2000 分钟，一次编译吃掉大半）。

### 2. 上传文件

把本目录的 4 个文件（含 `.github/` 子目录）上传到仓库根目录：

```
你的仓库/
├── .config
├── feeds.conf.default
├── diy.sh
└── .github/workflows/build.yml
```

> 注意 `.config` 开头有点，是隐藏文件。网页上传看不到时，用 `git add -f .config` 强制添加。

### 3. 启用 Actions

仓库 `Settings → Actions → General → Workflow permissions` 选 **Read and write permissions**。Fork 来的仓库 Actions 默认禁用，必须手动开。

### 4. 触发编译

`Actions` 页 → 左侧 `Build ImmortalWrt` → `Run workflow`。

### 5. 取件

编译完成（绿色 ✅）后进 run 页面，底部 Artifacts 下载 `immortalwrt-firmware`。

## 本套配置已包含 fullcone（NAT1）

针对你"换固件后必须保留 NAT1"的需求，本准备包已加两处：

1. **`build.yml`**：新增 `Apply fullcone kernel patch` 步骤，在 feeds 之后执行 `sonic-fullcone` 一键脚本（支持 25.12 + 内核 6.12，已核实）。
2. **`diy.sh`**：新增 `files/etc/uci-defaults/99-fullcone`，首次开机自动打开 fullcone 全局开关 + wan 区域 + UDP 协议。

> ⚠️ **关键冲突**：`sonic-fullcone` 和 Turbo ACC 的 fullcone 补丁**互斥**（内核补丁会冲突）。本套编译**不含 Turbo ACC**——Flow Offloading 用内核原生 `kmod-nft-offload`，BBR 用内核自带，fullcone 用 sonic 补丁。刷入后**不要再装 Turbo ACC / luci-app-turboacc**。

**刷入后验证 NAT1**（重要，状态不是以 LuCI 显示为准）：

```bash
# 1. 内核规则是否生成
nft list ruleset | grep fullcone

# 2. UCI 开关是否打开
uci show firewall | grep fullcone

# 3. 实测 NAT 类型（游戏主机/电脑上）
#    Windows: NatTypeTester 选 stun.l.google.com:19302 → 应为 Full Cone
#    Linux: pip install pystun3 && pystun3 → 应为 Full Cone
```

若仍非 NAT1：确认 WAN 口是公网 IP（非 100.64 / 192.168 段）、主机断电重启、联通桥接已生效。

## 编译前检查清单

- [x] 设备 x86_64（你的选择）→ `.config` 目标机型已匹配，无需改
- [x] fullcone 补丁 + 首次启动开启脚本 → 已加
- [ ] 插件列表符合需求？代理类只留了 HomeProxy，要换 OpenClash/PassWall 见下
- [ ] 已备份当前路由器配置：`sysupgrade -b /tmp/backup.tar.gz` 并下载到本地
- [ ] 确认机型有救砖路径（x86 一般是 TFTP/重装，风险低）

## 常见调整

### 换代理插件

编辑 `.config`，把 HomeProxy 那行换成其一（**只留一个**）：

```
CONFIG_PACKAGE_luci-app-openclash=y
CONFIG_PACKAGE_luci-app-passwall=y
CONFIG_PACKAGE_luci-app-daed=y      # dae 需 BTF/XDP，且要关 flow offloading
```

同时删掉 `.config` 里的 `CONFIG_PACKAGE_luci-app-homeproxy=y`，代理类只留一个。

### 换机型（非 x86_64）

`.config` 开头的 4 行是目标定义，去 `firmware-selector.immortalwrt.org` 搜你的型号，看 Target/Subtarget/Profile，然后修改。例如某 ARM 机型：

```
CONFIG_TARGET_armsr=y
CONFIG_TARGET_armsr_armv8=y
CONFIG_TARGET_DEVICE_armsr_armv8_DEVICE_generic=y
```

改完先跑一次 `make defconfig` 验证不报错（在 Codespaces 里），再提交编译。

### 加第三方插件

编辑 `diy.sh` 取消对应注释，或按格式追加：

```bash
git clone --depth=1 <仓库地址> package/<插件目录名>
```

加完必须回 `.config` 勾选对应 `CONFIG_PACKAGE_xxx=y`，否则不会编进固件。

### 固件大小

`.config` 里 `CONFIG_TARGET_ROOTFS_PARTSIZE=1024` 设的是 1GB 分区（默认 300MB）。插件多时 1GB 保险；x86 装到硬盘后可再扩容。

## 失败处理

| 现象 | 处理 |
|---|---|
| 某包 not found | 包名拼错或源里没有——去 `downloads.immortalwrt.org/releases/25.12.2/packages/x86_64/` 搜实际包名 |
| 依赖冲突 | 看 Actions 日志红色行，`make -j1 V=s` 能定位（可临时改 workflow） |
| 编译超时 | GitHub Actions 单次上限 6 小时；首次 2-3 小时通常够 |
| 刷入后不启动 | 用旧固件回退；x86 可 TFTP 或重新写盘 |

## 合规提醒

代理类插件的使用须遵守所在地区法律法规。本准备包仅用于固件编译技术实现。

---

*生成时间：2026-11-30 ｜ feeds commit 锁定于 25.12.2 发布时的官方版本*
