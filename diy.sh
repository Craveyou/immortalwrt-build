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
ls package/luci-app-lucky/Makefile && grep -E '^PKG_NAME|^PKG_VERSION' package/luci-app-lucky/Makefile

# --- 1b. 上游更新检查 LuCI 插件（本地编写，系统 → 上游更新检查）---
# 该目录随本仓库一起提交，位于仓库根目录 luci-app-upstream-check/
cp -r ../luci-app-upstream-check package/luci-app-upstream-check
echo "--- 上游检查插件已注入 ---"
grep -E '^PKG_NAME|^LUCI_DEPENDS' package/luci-app-upstream-check/Makefile

# 1c. 把本次编译的实际版本写进上游检查插件的默认配置
#     这样升级到新版本后，插件比较的是正确的基准版本
BUILD_VER=""
if [ -f ../.build-version ]; then
    BUILD_VER=$(cat ../.build-version)
elif [ -f .build-version ]; then
    BUILD_VER=$(cat .build-version)
fi
if [ -n "$BUILD_VER" ]; then
    UPSTREAM_CFG="package/luci-app-upstream-check/root/etc/uci-defaults/98-upstream-check"
    if [ -f "$UPSTREAM_CFG" ]; then
        sed -i "s|option current_tag '[^']*'|option current_tag '$BUILD_VER'|" "$UPSTREAM_CFG"
        echo "--- 上游检查基准版本已设为 $BUILD_VER ---"
        grep current_tag "$UPSTREAM_CFG"
    fi
fi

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
cat > files/etc/uci-defaults/99-fullcone <<'EOF'
#!/bin/sh
uci set firewall.@defaults[0].fullcone='1'
uci set firewall.@defaults[0].fullcone6='0'
uci commit firewall
/etc/init.d/firewall restart
logger -t fullcone "Full Cone NAT (NAT1) enabled via built-in fullcone (defaults.fullcone=1)"
EOF
chmod +x files/etc/uci-defaults/99-fullcone

# 3b. 默认禁用冲突服务（装上不开，需要时手动在 LuCI 启用）
cat > files/etc/uci-defaults/98-disable-conflicts <<'EOF'
#!/bin/sh
# DNS 二选一：默认都不开，DNS 走系统 dnsmasq
# 要用时二选一启用（别同时开两个）：
#   AdGuard Home 占 53，SmartDNS 改 6053 做其上游
for svc in Adguardhome adguardhome smartdns; do
    [ -x /etc/init.d/$svc ] && /etc/init.d/$svc disable 2>/dev/null
done

# HomeProxy：代理类装上不开（要与 DNS 配置协调，需要时手动启用）
[ -x /etc/init.d/homeproxy ] && /etc/init.d/homeproxy disable 2>/dev/null

# UPnP：fullcone 已覆盖入站需求，默认不开（需要游戏主机自动开端口再启用）
[ -x /etc/init.d/miniupnpd ] && /etc/init.d/miniupnpd disable 2>/dev/null

# Docker：暂时不跑容器，默认不开引擎（100MB+ 内存大户，需要时 /etc/init.d/dockerd enable）
[ -x /etc/init.d/dockerd ] && /etc/init.d/dockerd disable 2>/dev/null

# Lucky：核心尚未下载（由你在 LuCI 手动选版本安装），先禁用服务避免启动报错
# 装好核心后再 /etc/init.d/lucky enable
[ -x /etc/init.d/lucky ] && /etc/init.d/lucky disable 2>/dev/null

logger -t disable-conflicts "Conflicting services disabled by default; enable manually in LuCI"
EOF
chmod +x files/etc/uci-defaults/98-disable-conflicts

# 3c. Lucky 说明
# 不做首启自动安装：Lucky 核心（万吉版 3.8.1 等）由你在 LuCI 里
#   系统 -> 服务 -> Lucky 手动选择构建并下载安装。
# 插件会在 LuCI 中提供 8 种构建（标准/万吉/Beta/XiaoJV/小满/Docker...）一键切换。
# 提示：LuCI 里选版本时，镜像源请选「官网」(r66666)，GitHub 源只有 <=3.5.0 的旧版。

# 3d. 修改默认 LAN 网段与登录 IP
# 改的是整段（路由器管理地址 + DHCP 池 + 客户端网段），保证客户端与网关同网段
# LAN_IP   路由器管理 IP
# DHCP_FROM/TO  分配给客户端的地址范围（避开管理 IP 本身）
LAN_IP="192.168.111.14"
LAN_NETMASK="255.255.255.0"
DHCP_FROM="192.168.111.100"
DHCP_TO="192.168.111.250"

cat > files/etc/uci-defaults/97-lan-ip <<EOF
#!/bin/sh
# 修改默认 LAN 网段（编译期注入，首次启动执行一次）
uci set network.lan.ipaddr='${LAN_IP}'
uci set network.lan.netmask='${LAN_NETMASK}'

# DHCP 地址池同步改到新网段
uci set dhcp.lan.start='${DHCP_FROM}'
uci set dhcp.lan.limit='$((${DHCP_TO##*.} - ${DHCP_FROM##*.}))'

# 若已有 dnsmasq 池段(section 名不是 lan 的)，一并改掉
for s in \$(uci -q show dhcp | grep "=dhcp$" | cut -d. -f2 | cut -d= -f2); do
    if [ "\$s" != "lan" ] && [ -n "\$(uci -q get dhcp.\$s.start)" ]; then
        uci set dhcp.\$s.start='${DHCP_FROM}'
        uci set dhcp.\$s.limit='$((${DHCP_TO##*.} - ${DHCP_FROM##*.}))'
    fi
done

uci commit network
uci commit dhcp
logger -t lan-ip "LAN IP set to ${LAN_IP}, DHCP pool ${DHCP_FROM}-${DHCP_TO}"
EOF
chmod +x files/etc/uci-defaults/97-lan-ip

# 双保险：同时改 config_generate 里的默认值
# 这样即使 97-lan-ip 没执行，生成的 /etc/config/network 也是新 IP
if [ -f package/base-files/files/bin/config_generate ]; then
    sed -i "s|192\.168\.1\.1|${LAN_IP}|g" package/base-files/files/bin/config_generate
    echo "--- config_generate 默认 IP 已改 ---"
    grep -n 'ipad=\${ipaddr' package/base-files/files/bin/config_generate | head -3
fi

echo "--- LAN 网段配置已注入 ---"
echo "    管理 IP: ${LAN_IP}   DHCP 池: ${DHCP_FROM} - ${DHCP_TO}"

echo "===== DIY done ====="
