#!/usr/bin/env python3
"""检查固件内置第三方插件的上游版本，生成 Issue 标题/正文。

数据源：各插件上游仓库默认分支（或 immortalwrt/packages master）的 Makefile。
- 不使用 GitHub API，避免匿名限流；raw.githubusercontent.com 足够稳定。
- 版本基线保存在 .github/plugin-versions.json。只有相对基线发生变化才通知，
  通知后由 workflow 提交新基线，同一版本不会重复提醒。
"""

import argparse
import json
import os
import re
import sys
import tempfile
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STATE_FILE = ROOT / ".github" / "plugin-versions.json"

# 每个插件只追踪“真正会被编进固件的东西”：
# - master / packages：编译时自动拉 master，重跑 Actions 就会带上新版；
# - pinned：diy.sh 固定了 tag，需要手工改 tag。
PLUGINS = [
    {
        "id": "lucky",
        "name": "Lucky 管理插件",
        "repo": "whzhni1/luci-app-lucky",
        "ref": "HEAD",
        "makefile": "luci-app-lucky/Makefile",
        "howto": "diy.sh 每次 clone master；重跑 Actions（Build ImmortalWrt → Run workflow）即可，无需改代码。",
    },
    {
        "id": "openclash",
        "name": "OpenClash 插件",
        "repo": "vernesong/OpenClash",
        "ref": "HEAD",
        "makefile": "luci-app-openclash/Makefile",
        "howto": "diy.sh 每次 clone master；重跑 Actions 即可。Mihomo 内核在 LuCI「版本更新」单独下载，不受此项影响。",
    },
    {
        "id": "oaf",
        "name": "OpenAppFilter (OAF)",
        "repo": "destan19/OpenAppFilter",
        "ref": "HEAD",
        "makefile": "open-app-filter/Makefile",
        "howto": "diy.sh 每次 clone master；重跑 Actions 即可。",
    },
    {
        "id": "kenzok_adguard",
        "name": "AdGuard Home 界面 (kenzok78)",
        "repo": "kenzok78/luci-app-adguardhome",
        "ref": "HEAD",
        "makefile": "Makefile",
        "howto": "diy.sh 每次 clone main；重跑 Actions 即可。",
    },
    {
        "id": "adguardhome",
        "name": "AdGuard Home 核心",
        "repo": "immortalwrt/packages",
        "ref": "master",
        "makefile": "net/adguardhome/Makefile",
        "howto": "build.yml 从 immortalwrt/packages master 覆盖；重跑 Actions 即可，无需改代码。",
    },
    {
        "id": "smartdns",
        "name": "SmartDNS 核心 / 仪表盘",
        "repo": "immortalwrt/packages",
        "ref": "master",
        "makefile": "net/smartdns/Makefile",
        "howto": "build.yml 从 immortalwrt/packages master 覆盖（smartdns 与 smartdns-ui 同包）；重跑 Actions 即可。",
    },
    {
        "id": "luci_app_smartdns",
        "name": "SmartDNS LuCI 界面",
        "repo": "pymumu/luci-app-smartdns",
        "ref": "HEAD",
        "makefile": "Makefile",
        "howto": "diy.sh 每次 clone master；重跑 Actions 即可。",
    },
    {
        "id": "argon",
        "name": "Argon 主题",
        "repo": "jerrykuku/luci-theme-argon",
        "ref": "HEAD",
        "makefile": "Makefile",
        "pinned_tag": "v3.2.2",
        "howto": "diy.sh 固定了 --branch {pinned_tag}；需去上游确认新 tag，改完 diy.sh 后重跑 Actions。",
    },
    {
        "id": "bandix_core",
        "name": "Bandix 核心 (openwrt-bandix)",
        "repo": "timsaya/openwrt-bandix",
        "ref": "HEAD",
        "makefile": "openwrt-bandix/Makefile",
        "howto": "diy.sh 每次 clone master；重跑 Actions 即可。",
    },
    {
        "id": "bandix_luci",
        "name": "Bandix 界面 (luci-app-bandix)",
        "repo": "timsaya/luci-app-bandix",
        "ref": "HEAD",
        "makefile": "luci-app-bandix/Makefile",
        "howto": "diy.sh 每次 clone master；重跑 Actions 即可。",
    },
]


def http_get(url: str, tries: int = 4) -> str:
    last_err = None
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "plugin-watch/1.0"})
            with urllib.request.urlopen(req, timeout=30) as resp:
                return resp.read().decode("utf-8", "replace")
        except Exception as e:  # noqa: BLE001 - 汇总报错即可
            last_err = e
            if i + 1 < tries:
                time.sleep(2 * (i + 1))
    raise RuntimeError(str(last_err))


def fetch_version(plugin: dict) -> str:
    url = (
        f"https://raw.githubusercontent.com/{plugin['repo']}/{plugin['ref']}/"
        f"{plugin['makefile']}"
    )
    text = http_get(url)
    vm = re.search(r"^\s*PKG_VERSION\s*:?=\s*(\S+)", text, re.M)
    if not vm:
        raise ValueError(f"{url} 中未找到 PKG_VERSION")
    ver = vm.group(1).strip("\"'")
    rm = re.search(r"^\s*PKG_RELEASE\s*:?=\s*(\S+)", text, re.M)
    if rm:
        rel = rm.group(1).strip("\"'")
        return f"{ver}-r{rel}"
    return ver


def set_output(key: str, value: str) -> None:
    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a", encoding="utf-8") as f:
            f.write(f"{key}={value}\n")


def main() -> int:
    ap = argparse.ArgumentParser(description="检查插件上游版本")
    ap.add_argument("--dry-run", action="store_true", help="只检查并打印，不改基线、不写 Issue 文件")
    args = ap.parse_args()

    old = {}
    if STATE_FILE.exists():
        try:
            old = json.loads(STATE_FILE.read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            print(f"错误：基线文件 {STATE_FILE} 不是合法 JSON：{e}", file=sys.stderr)
            return 1

    latest = {}
    errors = []
    for p in PLUGINS:
        try:
            latest[p["id"]] = fetch_version(p)
        except Exception as e:  # noqa: BLE001
            errors.append(f"{p['name']} ({p['repo']}): {e}")

    if errors:
        print("查询上游版本失败，本次跳过（不改基线、不开 Issue）：", file=sys.stderr)
        for e in errors:
            print(f"  - {e}", file=sys.stderr)
        set_output("changed", "false")
        return 1

    print("===== 插件上游版本（基线 vs 上游当前）=====")
    for p in PLUGINS:
        pid = p["id"]
        print(f"{p['name']:<28} {old.get(pid, '(无基线)'):<22} -> {latest[pid]}")

    changed = []
    for p in PLUGINS:
        pid = p["id"]
        prev = old.get(pid)
        if prev is not None and prev != latest[pid]:
            changed.append((p, prev, latest[pid]))

    new_state = {p["id"]: latest[p["id"]] for p in PLUGINS}
    state_dirty = new_state != old

    if not changed:
        print("结论：无插件上游更新" + ("（本次初始化/补齐基线）" if not old else ""))
        set_output("changed", "false")
        if state_dirty and not args.dry_run:
            STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
            STATE_FILE.write_text(
                json.dumps(new_state, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
            )
            print(f"已写入基线文件：{STATE_FILE.relative_to(ROOT)}")
        return 0

    print(f"结论：发现 {len(changed)} 项更新")
    for p, prev, new in changed:
        print(f"  - {p['name']}: {prev} -> {new}")

    if args.dry_run:
        print("（dry-run：不修改基线、不生成 Issue 文件）")
        set_output("changed", "true")
        return 0

    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    title = "插件上游更新 (plugin-update)：" + "、".join(p["name"] for p, _, _ in changed) + f"（共 {len(changed)} 项）"

    lines = [
        "## 插件上游有新版本",
        "",
        f"检查时间：{now}",
        "",
        "| 插件 | 上游仓库 | 上次记录 | 上游当前 |",
        "|---|---|---|---|",
    ]
    for p, prev, new in changed:
        lines.append(
            f"| {p['name']} | [{p['repo']}](https://github.com/{p['repo']}) "
            f"| `{prev}` | **`{new}`** |"
        )

    lines += ["", "## 怎么更新", ""]
    for p, prev, new in changed:
        howto = p["howto"].format(pinned_tag=p.get("pinned_tag", ""))
        lines.append(f"- **{p['name']}**：{howto}")

    lines += [
        "",
        "## 通用步骤",
        "",
        "1. 确认要升级（担心不兼容的话可先只升其中一项，改 `diy.sh`/`.config` 后单独编一次验证）。",
        "2. Actions → **Build ImmortalWrt** → Run workflow（大部分插件重跑即可拉到最新 master）。",
        "3. 下载 `ext4-combined-efi.img.gz`，**保留配置** `sysupgrade`；刷前做 PVE 快照 + `sysupgrade -b`。",
        "",
        "> 说明：版本基线记录在 `.github/plugin-versions.json`，通知后会自动提交更新，同一版本不会重复提醒。",
        "> 本 Issue 由 `Plugin Upstream Watch` 自动创建，每周一北京时间约 09:30 检查一次；确认升级后请关闭本 Issue。",
    ]

    out_dir = Path(os.environ.get("RUNNER_TEMP", tempfile.gettempdir()))
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "plugin-issue-title.txt").write_text(title + "\n", encoding="utf-8")
    (out_dir / "plugin-issue-body.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(
        json.dumps(new_state, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    set_output("changed", "true")
    print(f"已生成 Issue 文件并更新基线：{STATE_FILE.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
