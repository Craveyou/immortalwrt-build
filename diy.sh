#!/bin/bash
# ImmortalWrt 25.12.2 编译前 DIY 脚本（在源码根目录执行）
# 用途：注入第三方插件（Lucky）+ 首次启动配置（fullcone 开、冲突服务关）
# 幂等：改完重跑编译即可

set -e

echo "===== DIY start ====="

# --- 1. Lucky（官方源没有，从作者仓库拉）---
# 仓库含 luci-app-lucky（LuCI 界面）+ lucky（核心）两个子目录
git clone --depth=1 https://github.com/gdy666/luci-app-lucky package/lucky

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

logger -t disable-conflicts "Conflicting services disabled by default; enable manually in LuCI"
EOF
chmod +x files/etc/uci-defaults/98-disable-conflicts

echo "===== DIY done ====="
