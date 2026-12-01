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

# 3c. 首次启动自动下载并启用 Lucky 万吉版（wanji）3.8.1
# Lucky 核心不在固件里，这里从官网拉对应架构的万吉版包并安装
cat > files/etc/uci-defaults/97-lucky-wanji <<'EOF'
#!/bin/sh
LUCKY_VER="3.8.1"
ARCH="x86_64"
DATA_DIR="/config/lucky.daji"

# 万吉版在官网 release.66666.host，路径规则：{tag}/{版本}_{variant}/{文件名}
# 注意：GitHub release 上只有旧版（<=3.5.0），新版只在官网
URL="https://release.66666.host/v${LUCKY_VER}/${LUCKY_VER}_wanji/lucky_${LUCKY_VER}_Linux_${ARCH}_wanji.tar.gz"
SHA256="c81713a6260f9b6d6fb2e7a1a28494f3ff0de0b1e2b0bb53d7694c626b9c435d"

need_install=1
if [ -x /usr/bin/lucky ] && /usr/bin/lucky -v 2>/dev/null | grep -q "$LUCKY_VER"; then
    need_install=0
fi

if [ "$need_install" = "1" ]; then
    logger -t lucky-wanji "Downloading Lucky wanji $LUCKY_VER ..."
    if wget -q -O /tmp/lucky_wanji.tar.gz "$URL"; then
        # 校验 sha256（不匹配则放弃安装）
        actual=$(sha256sum /tmp/lucky_wanji.tar.gz | awk '{print $1}')
        if [ "$actual" = "$SHA256" ]; then
            mkdir -p "$DATA_DIR"
            tar -xzf /tmp/lucky_wanji.tar.gz -C /tmp 2>/dev/null
            if [ -f /tmp/lucky ]; then
                mv /tmp/lucky /usr/bin/lucky
                chmod +x /usr/bin/lucky
                logger -t lucky-wanji "Lucky wanji $LUCKY_VER installed to /usr/bin/lucky"
            fi
        else
            logger -t lucky-wanji "sha256 mismatch, abort install"
        fi
        rm -f /tmp/lucky_wanji.tar.gz
    else
        logger -t lucky-wanji "Download failed: $URL"
    fi
fi

# 告知插件使用万吉版与数据目录
# 配置段为 config lucky 'lucky' -> UCI 路径 lucky.lucky.*
# 插件识别的关键字段：variant(构建) / mirror(镜像源) / release_type / configdir / binpath
uci set lucky.lucky.variant="wanji" 2>/dev/null
uci set lucky.lucky.mirror="r66666" 2>/dev/null
uci set lucky.lucky.release_type="stable" 2>/dev/null
uci set lucky.lucky.configdir="$DATA_DIR" 2>/dev/null
uci set lucky.lucky.binpath="/usr/bin/lucky" 2>/dev/null
uci set lucky.lucky.installed_version="$LUCKY_VER" 2>/dev/null
uci commit lucky 2>/dev/null

logger -t lucky-wanji "Lucky wanji setup done (target $LUCKY_VER)"
EOF
chmod +x files/etc/uci-defaults/97-lucky-wanji

echo "===== DIY done ====="
