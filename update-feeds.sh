#!/bin/sh
# 自动生成指定版本的 feeds.conf.default
# 用法：sh update-feeds.sh v25.12.3
#
# 原理：官方每个版本发布时都会生成一份 feeds.buildinfo，里面记录了该版本
#       实际使用的 feeds commit。这是权威来源，比手查 master 分支可靠。

VER="${1:-}"
if [ -z "$VER" ]; then
    echo "用法: sh update-feeds.sh <版本号>   例如: sh update-feeds.sh v25.12.3"
    exit 1
fi

# 去掉可能的 v 前缀用于目录名
DIR_VER="${VER#v}"

echo "===== 获取 $VER 对应的 feeds commit ====="

BUILDINFO="https://downloads.immortalwrt.org/releases/${DIR_VER}/targets/x86/64/feeds.buildinfo"

CONTENT=$(curl -sS --max-time 30 "$BUILDINFO" 2>/dev/null)

if [ -z "$CONTENT" ]; then
    echo "获取失败：$BUILDINFO"
    echo ""
    echo "该版本可能还没发布构建产物，试试以下地址确认："
    echo "  https://downloads.immortalwrt.org/releases/${DIR_VER}/targets/x86/64/"
    exit 1
fi

# 校验内容有效性（不能是 404 页面）
if ! echo "$CONTENT" | grep -q "src-git"; then
    echo "获取到的内容不是有效的 feeds.buildinfo："
    echo "$CONTENT" | head -5
    exit 1
fi

echo "$CONTENT"

# 写入 feeds.conf.default
OUT="feeds.conf.default"
if [ -f "$OUT" ]; then
    cp "$OUT" "${OUT}.bak.$(date +%Y%m%d%H%M%S)"
    echo ""
    echo "已备份原文件为 ${OUT}.bak.*"
fi

echo "$CONTENT" > "$OUT"
echo ""
echo "已写入 $OUT"
echo ""
echo "下一步："
echo "  1. 改 .github/workflows/build.yml 里的 git clone tag 为 $VER"
echo "     （当前行：git clone -b <tag> --depth=1 https://github.com/immortalwrt/immortalwrt.git source）"
echo "  2. push 到 GitHub 触发编译"
echo "  3. 也可顺手更新上游检查插件的 current_tag："
echo "     sed -i 's/option current_tag .*/option current_tag '$VER'/' \\"
echo "       luci-app-upstream-check/root/etc/uci-defaults/98-upstream-check"
