#!/bin/bash
# ImmortalWrt 25.12.2 编译前 DIY 脚本（在源码根目录执行）
# 用途：注入第三方插件（Lucky）+ 首次启动配置（fullcone 开、冲突服务关）
# 幂等：改完重跑编译即可

set -e

echo "===== DIY start ====="

# --- 1. Lucky 管理插件（只编 LuCI 界面，核心运行时自动下载）---
# 用 whzhni1 增强版：LuCI 里可一键切换 8 个构建（标准/万吉/Beta/XiaoJV/小满/Docker...）
# 核心不在固件里，插件首次启动时按架构自动下载；换版本不用重编译固件
git clone --depth=1 https://github.com/whzhni1/luci-app-lucky package/luci-app-lucky

echo "--- Lucky 插件已注入（核心运行时下载，可在 LuCI 切换万吉版）---"
# 注意：whzhni1 仓库结构是根目录下套一层 luci-app-lucky/ 子目录
ls package/luci-app-lucky/luci-app-lucky/Makefile && grep -E '^PKG_NAME|^PKG_VERSION' package/luci-app-lucky/luci-app-lucky/Makefile

# --- 1c. OpenClash（Vernesong，Mihomo 内核，替代 HomeProxy）---
# 不在 ImmortalWrt 官方 feeds 中，源码注入；内核不随固件打包，首次启动在 LuCI 下载
git clone --depth=1 https://github.com/vernesong/OpenClash package/openclash
echo "--- OpenClash 注入确认 ---"
ls package/openclash/luci-app-openclash/Makefile && grep -E '^PKG_NAME|^PKG_VERSION' package/openclash/luci-app-openclash/Makefile

# --- 1d. 应用过滤 OpenAppFilter v7（destan19 原版）---
# 官方 25.12.2 feed 里带的是旧版 open-app-filter(2026.04.20)，同样提供 appfilter/kmod-oaf 包名，
# 且 ubus 对象叫 appfilter、配置是 /etc/config/appfilter；
# 这里克隆的 v7 后端 ubus 对象叫 fwx（/etc/config/fwx），必须与 luci-app-oaf 7.0 配套。
# build.yml 会在 feeds install 之后删除 feed 的旧 open-app-filter，只保留本仓库克隆的三件套：
#   appfilter(后端 /usr/bin/oafd) + kmod-oaf(内核模块) + luci-app-oaf(界面，带中文 po/zh_Hans)
git clone --depth=1 https://github.com/destan19/OpenAppFilter package/openappfilter
echo "--- OpenAppFilter 注入确认 ---"
grep -E '^PKG_NAME|^PKG_VERSION' package/openappfilter/open-app-filter/Makefile

# --- 1b2. Bandix 流量监控（eBPF，替代 nlbwmon）---
# 官方预编译二进制包，Build/Compile 为空，不现场编 Rust；前端带 zh_Hans 中文。
# 两个仓库须分别 clone 到 package/ 下（Makefile 用 $(TOPDIR)/feeds/luci/luci.mk）
git clone --depth=1 https://github.com/timsaya/openwrt-bandix package/openwrt-bandix
git clone --depth=1 https://github.com/timsaya/luci-app-bandix package/luci-app-bandix
echo "--- Bandix 注入确认 ---"
grep -E '^PKG_NAME|^PKG_VERSION' package/openwrt-bandix/openwrt-bandix/Makefile
grep -E '^PKG_VERSION|^LUCI_DEPENDS' package/luci-app-bandix/luci-app-bandix/Makefile

# --- 1b3. AdGuard Home 换 kenzok78 第三方版（Lua 界面：概览/基础设置/运维/日志/手动配置）---
# 该版 PKG_NAME 也是 luci-app-adguardhome，与官方 feed 同名。
# 注意：kenzok78 仓库根目录就是包（Makefile/htdocs/luasrc/root），没有内层目录；
#       克隆到独立目录，稍后由 build.yml 在 feeds install 之后接管：删官方包 + 移动到 package/luci-app-adguardhome。
# 官方核心 adguardhome（v1.0.0）仍在 .config 里，固件自带核心，界面直接用 /usr/bin/AdGuardHome。
git clone --depth=1 https://github.com/kenzok78/luci-app-adguardhome package/kenzok78-adguardhome
echo "--- AdGuard Home 第三方版已克隆（待 build.yml 接管）---"
grep -E '^PKG_NAME|^PKG_VERSION|^LUCI_DEPENDS' package/kenzok78-adguardhome/Makefile

# --- 1e. Argon 主题 v3.2.2（2026-12-14 最新稳定版，替代 feeds 锁定的 2.4.7）---
# v3.0 起主题设置已并入 luci-theme-argon（内置配置页与 RPC），不再需要独立 luci-app-argon-config；
# 旧独立插件（1.0-r20261008）会重复安装主题内置的配置页/图标，报 "trying to overwrite ... owned by luci-theme-argon"。
# 翻译包名沿用 luci-i18n-argon-config-<lang>（上游 Makefile 里 LUCI_BASENAME:=argon-config）。
# 仓库根目录就是包，先克隆到临时目录，稍后由 build.yml 在 feeds install 之后接管替换 feed 同名包。
git clone --depth=1 --branch v3.2.2 https://github.com/jerrykuku/luci-theme-argon package/argon-theme-src
echo "--- Argon 主题已克隆（待 build.yml 接管）---"
grep -E '^PKG_VERSION|^PKG_RELEASE|^LUCI_BASENAME' package/argon-theme-src/Makefile

# --- 1f. SmartDNS LuCI 界面：pymumu 上游 1.2026.48.3（替代 feeds 锁定的 1.2025.47.2）---
# 核心 smartdns 仍在 feeds/packages/net/smartdns，由 build.yml 覆盖到 48.5（与界面版本配套）。
# 仓库根目录就是包，同样先克隆到临时目录待 build.yml 接管。
git clone --depth=1 https://github.com/pymumu/luci-app-smartdns package/smartdns-luci-src
echo "--- SmartDNS LuCI 界面已克隆（待 build.yml 接管）---"
grep -E '^PKG_NAME|^PKG_VERSION' package/smartdns-luci-src/Makefile

# --- 2. 其他第三方插件示例（默认关闭，按需取消注释）---
# Nikki（Mihomo 内核）
# git clone --depth=1 https://github.com/nikkinikki-org/OpenWrt-nikki package/nikki
# Passwall2（官方源只有 passwall）
# git clone --depth=1 https://github.com/Openwrt-Passwall/passwall-packages package/passwall2

# --- 3. 首次启动配置 ---
mkdir -p files/etc/uci-defaults

# 3a. 开启 fullcone（NAT1）
# 注意：ImmortalWrt 官方 firewall4 补丁只有全局开关 defaults.fullcone（IPv4）/ fullcone6（IPv6）
# 没有 zone 级开关，也没有 fullcone_proto——那是 sonic-fullcone 特有的，别写错
# 这里只 commit 配置，不要在这里 restart firewall：S10boot 时 network 还没启动（S20），
# 而 firewall 服务在 S19 本来就会读取已提交的配置启动。
cat > files/etc/uci-defaults/99-fullcone <<'EOF'
#!/bin/sh
uci set firewall.@defaults[0].fullcone='1'
uci set firewall.@defaults[0].fullcone6='0'
# Bandix 硬前提：关闭硬件流量卸载（eBPF 与硬件 offload 抢同一条数据路径，开着会统计失效）
uci set firewall.@defaults[0].flow_offloading='0'
uci set firewall.@defaults[0].flow_offloading_hw='0'
uci commit firewall
logger -t fullcone "Full Cone NAT (NAT1) enabled via built-in fullcone (defaults.fullcone=1)"
EOF
chmod +x files/etc/uci-defaults/99-fullcone

# 3b. 服务启停校准：全新安装默认只开 OAF；保留配置升级按你保存的 UCI 配置还原
# 背景：sysupgrade“保留配置”时，备份里会自动生成 /etc/uci-defaults/10_disable_services
#       （只包含升级前就已禁用的服务），而新固件 rootfs 里的所有 init 脚本默认带 S 链接。
#       所以升级后哪些服务该开，要以恢复回来的 /etc/config 为准，不能无条件 disable：
#       - 全新安装：AdGuardHome/smartdns/lucky/openclash/miniupnpd 的配置默认未启用（或不存在），
#         会走 disable 分支，保持“装而不开”；
#       - 保留配置升级：配置里 enabled=1 的服务补建/保留开机链接，enabled=0 的继续禁用。
# 注意：固件里有两个只差大小写的 init 脚本，别混淆：
#   - 小写 /etc/init.d/adguardhome：官方核心包自带的 init（只用它的 /usr/bin/AdGuardHome 二进制），
#     读 /etc/config/adguardhome，默认 enabled=0，必须永远禁用；
#   - 大写 /etc/init.d/AdGuardHome：kenzok78 界面实际使用的 init（读 /etc/config/AdGuardHome +
#     /etc/AdGuardHome.yaml），只有它按配置决定启停。
cat > files/etc/uci-defaults/98-disable-conflicts <<'EOF'
#!/bin/sh
# 确保服务启用；若原镜像里没有 S 链接（rcS 的启动列表可能已展开），
# 后台延迟补一次 start，避免升级后要等第二次重启才起来。
ensure_enabled() {
    _svc="$1"
    _had=0
    ls /etc/rc.d/S??"$_svc" >/dev/null 2>&1 && _had=1
    /etc/init.d/$_svc enable 2>/dev/null
    if [ "$_had" = 0 ]; then
        ( sleep 5; /etc/init.d/$_svc start ) </dev/null >/dev/null 2>&1 &
    fi
}

uci_one() { uci -q get "$1" 2>/dev/null; }

# 官方核心包的小写/变体 init：永远禁用
for svc in adguardhome Adguardhome; do
    [ -x /etc/init.d/$svc ] && /etc/init.d/$svc disable 2>/dev/null
done

# AdGuardHome（kenzok78 实际服务）：配置启用且 YAML 存在才开
if [ -x /etc/init.d/AdGuardHome ]; then
    if [ "$(uci_one AdGuardHome.AdGuardHome.enabled)" = "1" ] && [ -f /etc/AdGuardHome.yaml ]; then
        ensure_enabled AdGuardHome
    else
        /etc/init.d/AdGuardHome disable 2>/dev/null
    fi
fi

# SmartDNS：配置 enabled=1 才开（默认 0）
if [ -x /etc/init.d/smartdns ]; then
    if [ "$(uci_one 'smartdns.@smartdns[0].enabled')" = "1" ]; then
        ensure_enabled smartdns
    else
        /etc/init.d/smartdns disable 2>/dev/null
    fi
fi

# Lucky：按配置 enabled=1 还原自启，不要求核心 /usr/bin/lucky 已存在
# （核心运行时下载，不随固件/配置备份；lucky 的 init 在核心缺失时会自动触发下载脚本，
#  保留配置升级后开机会自行补下核心。全新安装默认 enabled=0，仍走 disable 分支）
if [ -x /etc/init.d/lucky ]; then
    if [ "$(uci_one lucky.lucky.enabled)" = "1" ]; then
        ensure_enabled lucky
    else
        /etc/init.d/lucky disable 2>/dev/null
    fi
fi

# OpenClash：代理类默认关闭，配置 enable=1 才开
if [ -x /etc/init.d/openclash ]; then
    if [ "$(uci_one openclash.config.enable)" = "1" ]; then
        ensure_enabled openclash
    else
        /etc/init.d/openclash disable 2>/dev/null
    fi
fi

# UPnP：fullcone 已覆盖入站需求，配置 enabled=1 才开
if [ -x /etc/init.d/miniupnpd ]; then
    if [ "$(uci_one upnpd.config.enabled)" = "1" ]; then
        ensure_enabled miniupnpd
    else
        /etc/init.d/miniupnpd disable 2>/dev/null
    fi
fi

# 注意：不要把 oaf/dockerd/mwan3/pbr 写进任何服务列表：
#   - OAF 的 init 叫 appfilter（不是 oaf），由 99-oaf-enable 负责启用；
#   - dockerd / mwan3 / pbr 未选入本固件，不存在对应的 init 脚本。

logger -t disable-conflicts "Service boot links reconciled from saved config"
EOF
chmod +x files/etc/uci-defaults/98-disable-conflicts

# 3b1. SmartDNS 官方仪表盘（smartdns-ui，端口 6080）默认配置
# 包本体已在 .config 选入（CONFIG_PACKAGE_smartdns-ui=y）；
# smartdns init 脚本只在 UCI 的 ui=1 时才会生成 plugin smartdns_ui.so 与 smartdns-ui.ip 配置。
# ui_data_dir 必须显式指向持久目录 /etc/smartdns-ui：init 默认值是 /var/lib/smartdns（tmpfs），
# 重启/升级后数据库（含登录密码）会丢，sysupgrade.conf 保留 /etc/smartdns-ui/ 也失去意义。
# 服务本身仍由 98-disable-conflicts 默认禁用，需用 SmartDNS 时手动启用后 6080 才可访问。
cat > files/etc/uci-defaults/96-smartdns-ui <<'EOF'
#!/bin/sh
if uci -q get smartdns.@smartdns[0].enabled >/dev/null 2>&1; then
    uci set smartdns.@smartdns[0].ui='1'
    uci set smartdns.@smartdns[0].ui_port='6080'
    uci set smartdns.@smartdns[0].ui_data_dir='/etc/smartdns-ui'
    uci commit smartdns
fi
mkdir -p /etc/smartdns-ui
exit 0
EOF
chmod +x files/etc/uci-defaults/96-smartdns-ui

# 3c. Lucky 说明
# 不做首启自动安装：Lucky 核心（万吉版 3.8.1 等）由你在 LuCI 里
#   系统 -> 服务 -> Lucky 手动选择构建并下载安装。
# 插件会在 LuCI 中提供 8 种构建（标准/万吉/Beta/XiaoJV/小满/Docker...）一键切换。
# 提示：LuCI 里选版本时，镜像源请选「官网」(r66666)，GitHub 源只有 <=3.5.0 的旧版。

# 3d. 默认 LAN 网段 —— 必须是 192.168.111.1
# 生产环境：LAN=192.168.111.0/24，网关 .1，PVE 管理 IP 是 192.168.111.2
# 不写这个脚本，全新写盘刷入后会回到固件默认的 192.168.1.1 ——
# 结果就是 PVE 管理网关消失、全家拿不到 DHCP，必须先手动给电脑配静态 IP 才能进 LuCI。
cat > files/etc/uci-defaults/97-lan-ip <<'EOF'
#!/bin/sh
uci set network.lan.ipaddr='192.168.111.1'
uci set network.lan.netmask='255.255.255.0'
uci set dhcp.lan.start='100'
uci set dhcp.lan.limit='150'
uci set dhcp.lan.leasetime='12h'
uci commit network
uci commit dhcp
logger -t lan-ip "LAN set to 192.168.111.1/24, DHCP 100-249"
exit 0
EOF
chmod +x files/etc/uci-defaults/97-lan-ip

# 3e. OAF 应用过滤：默认启用 + 首次启动自检
# 服务真名是 appfilter（/usr/bin/oafd + /etc/init.d/appfilter + /etc/config/fwx），
# 不是 oaf。旧脚本里 disable oaf 从来没生效过，属于写错了服务名。
# 这个脚本排在 98-disable-conflicts 之后（按文件名顺序执行），确保不被再次关掉。
# 时序注意：uci-defaults 在 S10boot 执行，此时 network（S20）尚未启动，br-lan 还不存在；
# appfilter 自己的 init 优先级是 S96，肯定会在网络之后由 rcS 拉起。所以这里只 enable，
# 不要在这里 restart/oafd——旧版在 S10 就 restart 只能靠 procd respawn 兜底。
# 自检报告改为后台延迟生成：等 oafd 真的起来（最多约 60 秒）后再写 /tmp/oaf-diag.log。
cat > files/etc/uci-defaults/99-oaf-enable <<'EOF'
#!/bin/sh
oaf_had_link=0
if [ -x /etc/init.d/appfilter ]; then
    ls /etc/rc.d/S??appfilter >/dev/null 2>&1 && oaf_had_link=1
    /etc/init.d/appfilter enable 2>/dev/null
fi

# 后台补启动 + 延迟自检：
# - 若原镜像没有 S 链接（rcS 启动列表可能已展开），等 br-lan 起来后手动拉起 appfilter；
# - 若已有链接，rcS 会在 S96 自己启动，这里只等待并写报告；
# - 最多等约 60 秒，等 oafd 起来后写 /tmp/oaf-diag.log，避免 S10 阶段误报“无进程”。
(
    if [ "$oaf_had_link" = 0 ]; then
        i=0
        while [ "$i" -lt 20 ]; do
            ip link show br-lan 2>/dev/null | grep -qE 'state UP|LOWER_UP' && break
            sleep 1
            i=$((i + 1))
        done
        /etc/init.d/appfilter start >/dev/null 2>&1
    fi
    i=0
    while [ "$i" -lt 30 ]; do
        ps w 2>/dev/null | grep -q '[o]afd' && break
        sleep 2
        i=$((i + 1))
    done
    {
        echo "===== OAF 自检 $(date '+%F %T') ====="
        echo "--- 1. 已安装的包 ---"
        (apk info 2>/dev/null || opkg list-installed 2>/dev/null) | grep -iE 'appfilter|oaf' || echo "(无)"
        echo "--- 2. 内核模块文件 ---"
        find /lib/modules -iname 'oaf*' 2>/dev/null || echo "(无)"
        echo "--- 3. 模块加载状态 ---"
        lsmod | grep -i oaf || echo "(oaf 模块未加载)"
        echo "--- 4. 进程 ---"
        ps w | grep -iE 'oafd|rule_manager' | grep -v grep || echo "(无进程)"
        echo "--- 5. 服务开关 ---"
        /etc/init.d/appfilter enabled 2>/dev/null && echo "appfilter: enabled" || echo "appfilter: disabled"
        echo "--- 6. 配置文件 ---"
        ls -l /etc/config/fwx /etc/config/appfilter /etc/fwxd/ 2>/dev/null
        echo "--- 7. ubus 对象 ---"
        ubus list 2>/dev/null | grep -iE 'oaf|fwx|appfilter' || echo "(无 ubus 对象)"
        echo "--- 8. 启动日志 ---"
        logread 2>/dev/null | grep -iE 'oaf|appfilter|oafd' | tail -20 || echo "(无日志)"
    } > /tmp/oaf-diag.log 2>&1
) </dev/null >/dev/null 2>&1 &

logger -t oaf-enable "OAF(appfilter) enabled; diagnostics will be written to /tmp/oaf-diag.log after boot"
exit 0
EOF
chmod +x files/etc/uci-defaults/99-oaf-enable

# --- 3f. 上游更新检查脚本（固件自带，省掉每次刷机后的手工部署）---
# 只打脚本 + cron + 保留清单；SendKey 绝不打进仓库（本仓库是公开的）。
# 刷完后手填一次即可：
#   echo 'SERVERCHAN_KEY=SCTxxxxx' > /etc/upstream-check.conf && chmod 600 /etc/upstream-check.conf
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cp "$SCRIPT_DIR/openwrt/upstream-check.sh" files/etc/upstream-check.sh
chmod +x files/etc/upstream-check.sh

cat > files/etc/uci-defaults/99-upstream-check <<'EOF'
#!/bin/sh
# 脚本本体已在固件里（/etc/upstream-check.sh）；这里只挂 cron 与保留清单。
# SendKey 由用户刷完手填到 /etc/upstream-check.conf（不进公开仓库）。

chmod +x /etc/upstream-check.sh 2>/dev/null

# 每天 09:17（路由器本地时间）检查上游 stable_version
grep -q 'upstream-check.sh' /etc/crontabs/root 2>/dev/null || \
    echo '17 9 * * * /etc/upstream-check.sh' >> /etc/crontabs/root
/etc/init.d/cron enable 2>/dev/null
/etc/init.d/cron restart 2>/dev/null

# 保留配置升级清单（幂等追加）：脚本本体随固件走不必列入，
# 其余是运行时数据/凭据/配置，固件首启自动写入 sysupgrade.conf，不依赖刷后手工补
for p in /etc/upstream-check.conf /etc/upstream-check.state \
         /etc/AdGuardHome.yaml /etc/AdGuardHome/ /etc/smartdns-ui/ \
         /etc/rustdesk-server/ /etc/oaf/; do
    grep -qxF "$p" /etc/sysupgrade.conf 2>/dev/null || echo "$p" >> /etc/sysupgrade.conf
done

exit 0
EOF
chmod +x files/etc/uci-defaults/99-upstream-check

echo "===== DIY done ====="
