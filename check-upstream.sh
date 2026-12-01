#!/bin/sh
# ImmortalWrt 上游版本监控
# 用法：sh check-upstream.sh
# 输出：当前编译版本 / 上游最新稳定版 / 是否需要重编译

CURRENT_TAG="v25.12.2"   # 改成你当前固件用的 tag

echo "===== ImmortalWrt 上游版本检查 ====="
echo "当前固件版本: $CURRENT_TAG"

# 注意：ImmortalWrt 不发 GitHub Release（API 返回 404），数据源是官网目录
LATEST=$(curl -sS --max-time 25 "https://downloads.immortalwrt.org/releases/" 2>/dev/null \
  | grep -oE '2[56]\.[0-9]+\.[0-9]+' | sort -V -u | tail -1)

if [ -z "$LATEST" ]; then
    echo "查询失败（网络问题），稍后再试"
    exit 1
fi

echo "上游最新稳定版: v$LATEST"

if [ "v$LATEST" = "$CURRENT_TAG" ]; then
    echo "结论: 已是最新，无需重编译"
else
    echo "结论: 有新版本 v$LATEST，需要重编译"
    echo ""
    echo "重编译步骤："
    echo "  1. 改 build.yml 的 git clone tag: $CURRENT_TAG -> v$LATEST"
    echo "  2. 改 feeds.conf.default 里的两个 commit 为 v$LATEST 对应的 commit"
    echo "     (去 https://github.com/immortalwrt/luci 和 immortalwrt/packages 查最新 commit)"
    echo "  3. push 后自动触发 Actions 编译"
    echo "  4. 下载固件后 sysupgrade 升级（保留配置）"
    echo ""
    echo "查 feeds commit 的命令："
    echo "  curl -sS https://api.github.com/repos/immortalwrt/luci/commits/master | grep -m1 '\"sha\"'"
    echo "  curl -sS https://api.github.com/repos/immortalwrt/packages/commits/master | grep -m1 '\"sha\"'"
fi

echo ""
echo "===== Lucky 版本检查 ====="
echo "官网（新版都在这里，含万吉版 3.8.1+）："
echo "  https://release.66666.host/"
LUCKY_GH=$(curl -sS --max-time 20 -H "User-Agent: curl" \
  "https://api.github.com/repos/gdy666/lucky/releases/latest" 2>/dev/null \
  | grep -o '"tag_name": *"[^"]*"' | head -1 | sed 's/.*"tag_name": *"//;s/"//')
echo "  GitHub release 最新（仅旧版，<=3.5.0）: ${LUCKY_GH:-查询失败}"

echo ""
echo "===== 订阅上游更新 ====="
echo "1. GitHub 仓库订阅（推荐）:"
echo "   https://github.com/immortalwrt/immortalwrt/releases"
echo "   点 Watch -> Custom -> 只勾 Releases，有新版会邮件通知"
echo ""
echo "2. GitHub API 轮询（可挂到定时任务）:"
echo "   curl -sS https://api.github.com/repos/immortalwrt/immortalwrt/tags | grep -o '\"name\": \"v[0-9.]*\"'"
echo ""
echo "3. 恩山论坛 ImmortalWrt 板块（社区经验，以官方文档为准）"
echo "   https://www.right.com.cn/forum/forum-46-1.html"
echo ""
echo "4. 官网 releases 目录（本脚本用的数据源）:"
echo "   https://downloads.immortalwrt.org/releases/"
