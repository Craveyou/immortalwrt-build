#!/bin/sh
# ============================================================
# upstream-check.sh — 检查 ImmortalWrt 上游稳定版，有新版推微信
#
# 依赖：curl（推微信用）+ 三者之一（curl / uclient-fetch / wget）拉版本
# 配置：/etc/upstream-check.conf  内含 SERVERCHAN_KEY=SCTxxxxx
# 状态：/etc/upstream-check.state 记录已通知过的上游版本，避免重复推送
# 日志：/tmp/upstream-check.log + syslog (logger -t upstream-check)
#
# 用法：
#   /etc/upstream-check.sh           正常检查（cron 调用）
#   /etc/upstream-check.sh --test    只发一条测试消息，不检查版本
#   /etc/upstream-check.sh --force   忽略去重，强制检查并推送
#   /etc/upstream-check.sh --debug   只打印解析过程，不推送（排障用）
#   /etc/upstream-check.sh --help
#
# cron（每天 09:17，避开整点高峰）：
#   17 9 * * * /etc/upstream-check.sh
# ============================================================

CONF=/etc/upstream-check.conf
STATE=/etc/upstream-check.state
LOGFILE=/tmp/upstream-check.log
API="https://downloads.immortalwrt.org/.versions.json"
TAG=upstream-check

log() {
    logger -t "$TAG" "$*" 2>/dev/null
    printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOGFILE" 2>/dev/null
    echo "[$TAG] $*"
}

die() { log "ERROR: $*"; exit 1; }

usage() {
    sed -n '2,19p' "$0"
}

# ---------- 参数 ----------
MODE=normal
case "$1" in
    --test)  MODE=test ;;
    --force) MODE=force ;;
    --debug) MODE=debug ;;
    --help|-h) usage; exit 0 ;;
    '') ;;
    *) die "未知参数: $1（用 --help 查看用法）" ;;
esac

# ---------- 配置 ----------
SERVERCHAN_KEY=""
if [ -f "$CONF" ]; then
    . "$CONF"
fi

# ---------- 数字与版本比较（busybox 没有 sort -V，自己实现） ----------
num() {
    case "$1" in
        ''|*[!0-9]*) echo 0 ;;
        *) echo "$1" ;;
    esac
}

# ver_gt A B  ->  A > B 时返回 0，否则返回 1（只比 a.b.c 三段数字）
ver_gt() {
    _a="$1"; _b="$2"
    _a1=$(num "${_a%%.*}"); _ar="${_a#*.}"
    _b1=$(num "${_b%%.*}"); _br="${_b#*.}"

    case "$_ar" in
        *.*) _a2=$(num "${_ar%%.*}"); _a3=$(num "${_ar#*.}") ;;
        *)   _a2=$(num "$_ar");       _a3=0 ;;
    esac
    case "$_br" in
        *.*) _b2=$(num "${_br%%.*}"); _b3=$(num "${_br#*.}") ;;
        *)   _b2=$(num "$_br");       _b3=0 ;;
    esac

    [ "$_a1" -gt "$_b1" ] && return 0
    [ "$_a1" -lt "$_b1" ] && return 1
    [ "$_a2" -gt "$_b2" ] && return 0
    [ "$_a2" -lt "$_b2" ] && return 1
    [ "$_a3" -gt "$_b3" ] && return 0
    return 1
}

# ---------- 微信推送 ----------
push() {
    _title="$1"; _desp="$2"
    if [ -z "$SERVERCHAN_KEY" ]; then
        log "未配置 SERVERCHAN_KEY，跳过推送（文件: $CONF）"
        return 1
    fi
    if ! command -v curl >/dev/null 2>&1; then
        log "缺少 curl，无法推送。装一个: opkg install curl  /  apk add curl"
        return 1
    fi
    _resp=$(curl -fsS --max-time 25 -X POST "https://sctapi.ftqq.com/${SERVERCHAN_KEY}.send" \
              --data-urlencode "title=$_title" \
              --data-urlencode "desp=$_desp" 2>&1)
    case "$_resp" in
        *'"code":0'*|*'"code": 0'*)
            log "推送成功"
            return 0 ;;
        *)
            log "推送失败，返回: $_resp"
            return 1 ;;
    esac
}

# ---------- 测试模式：不发版本，直接验证通道 ----------
if [ "$MODE" = test ]; then
    log "测试模式：发送一条测试消息"
    if push "Upstream Watch 推送测试" "收到这条说明路由器到微信的通道已经通了。以后 ImmortalWrt 上游发布新稳定版，会推到这里。"; then
        exit 0
    else
        exit 1
    fi
fi

# ---------- 本地版本（路由器实际在跑的） ----------
LOCAL=""
if [ -f /etc/openwrt_release ]; then
    LOCAL=$(. /etc/openwrt_release; printf '%s' "$DISTRIB_RELEASE")
fi
[ -n "$LOCAL" ] || die "读不到 /etc/openwrt_release 里的 DISTRIB_RELEASE"

# ---------- 上游版本 ----------
fetch_upstream() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsS --max-time 20 "$API"
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -q -O - "$API" 2>/dev/null
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O - "$API" 2>/dev/null
    else
        log "没有 curl / uclient-fetch / wget，无法联网检查"
        return 1
    fi
}

JSON=$(fetch_upstream) || die "拉取 $API 失败（检查 DNS 或外网）"
[ -n "$JSON" ] || die "上游返回为空"

# 解析 stable_version。
# 不用 tr 压缩空白：部分 busybox 的 tr 不认 [:space:] 字符类，
# 会把它当成字面字符集把 s/p/a/c/e 删掉，反而破坏 "stable_version"。
# awk -F'"' 按双引号切分，对 {"stable_version": "x"} 和压缩版 {"stable_version":"x"} 都成立。
UP=$(printf '%s\n' "$JSON" | awk -F'"' '
    /"stable_version"/ {
        v = $4
        gsub(/[ \t\r]/, "", v)
        print v
        exit
    }')
[ -n "$UP" ] || die "解析 stable_version 失败，原始返回前 200 字符: $(printf '%s' "$JSON" | head -c 200)"

if [ "$MODE" = debug ]; then
    log "===== DEBUG ====="
    log "本地 DISTRIB_RELEASE = [$LOCAL]"
    log "上游原始返回(前300字符) = $(printf '%s' "$JSON" | head -c 300)"
    log "解析 stable_version   = [$UP]"
    log "=====  END  ====="
    exit 0
fi

# ---------- 判定 ----------
if [ "$LOCAL" = "$UP" ]; then
    log "已是最新：本地 $LOCAL = 上游 $UP"
    rm -f "$STATE"
    exit 0
fi

if ! ver_gt "$UP" "$LOCAL"; then
    log "本地 $LOCAL 不低于上游 $UP（可能在跑测试版），无需通知"
    exit 0
fi

LAST=""
[ -f "$STATE" ] && LAST=$(cat "$STATE" 2>/dev/null)

if [ "$MODE" != force ] && [ "$LAST" = "$UP" ]; then
    log "上游 $UP 已通知过，本地仍为 $LOCAL，本次不重复推送"
    exit 0
fi

TITLE="ImmortalWrt 新版 v${UP}（本地 v${LOCAL}）"
DESP="**上游发布了新的稳定版**

- 上游 stable：v${UP}
- 路由器当前：v${LOCAL}
- 下载目录：https://downloads.immortalwrt.org/releases/${UP}/targets/x86/64/

刷机前先 \`qm snapshot 100\`，刷完重跑 NAT1 验证脚本。"

log "发现新版本：$LOCAL -> $UP，开始推送"
if push "$TITLE" "$DESP"; then
    printf '%s\n' "$UP" > "$STATE"
    log "已记录通知状态，同一版本不再重复推送"
    exit 0
else
    exit 1
fi
