#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""车外截图「字节级基线」管理 —— 用 md5 清单代替 PNG 大文件。

为什么用 md5 清单而不是把 PNG 存进仓库
--------------------------------------
基线截图若放在 `projects/HighwayDrive/_shots/` 里，会被 `git clean -xfd` 整个删掉
（`_shots/` 在 .gitignore 中）。本项目的基线已经被这样清掉过一次，
所以基线改成**纯文本 md5 清单**，放在**可入库**的位置：

    projects/HighwayDrive/config/ext_shots.md5

清单格式（`<md5>  <文件名>`，与 md5sum 同格式，注释行以 # 开头）：

    # ext_01_front34.png
    c8b74c84...  ext_01_front34.png

用法：
    python tools/ext_baseline.py refresh    # 重跑一次 exterior，把当前 md5 写进清单
    python tools/ext_baseline.py check      # 重跑一次 exterior，与清单逐项比对（不匹配即 FAIL）
    python tools/ext_baseline.py show       # 只打印清单内容

说明：`check` 需要配合 `--fixed-fps 60` 才能得到稳定结果
（固定帧步长后物理积分确定，同一份代码连跑两次截图逐字节一致）。
`refresh` 与 `check` 都自带 `--fixed-fps 60`。
"""
import argparse
import hashlib
import subprocess
import sys
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parent.parent
PROJECT = WORKSPACE / "projects" / "HighwayDrive"
ENGINE_DIR = WORKSPACE / "engine" / "godot-4.2.2-stable"
MANIFEST = PROJECT / "config" / "ext_shots.md5"
SHOTS = PROJECT / "_shots"
PREFIX = "ext_"


def find_godot() -> Path:
    for name in (
        "Godot_v4.2.2-stable_win64_console.exe",
        "Godot_v4.2.2-stable_win64.exe",
    ):
        cand = ENGINE_DIR / name
        if cand.exists():
            return cand
    raise SystemExit(f"[FAIL] 找不到引擎：{ENGINE_DIR}")


def run_exterior(godot: Path, fixed_fps: int = 60) -> None:
    """跑一次车外环绕拍摄，产出 ext_*.png。"""
    cmd = [
        str(godot),
        "--path",
        str(PROJECT),
        "--resolution",
        "1280x720",
    ]
    if fixed_fps > 0:
        cmd += ["--fixed-fps", str(fixed_fps)]
    cmd += ["--", "--auto-start", "0", "--exterior-shot"]
    proc = subprocess.run(
        cmd,
        cwd=str(WORKSPACE),
        capture_output=True,
        text=True,
        timeout=300,
        encoding="utf-8",
        errors="replace",
    )
    log = (proc.stdout or "") + "\n" + (proc.stderr or "")
    bad = [
        ln
        for ln in log.splitlines()
        if "SCRIPT ERROR" in ln or "Parse Error" in ln or "add_child() failed" in ln
    ]
    if bad:
        print("[FAIL] 运行出现脚本错误：")
        for ln in bad[:3]:
            print("       ", ln.strip()[:140])
        raise SystemExit(1)


def collect() -> dict[str, str]:
    """收集当前 ext_*.png 的 md5。"""
    out = {}
    if not SHOTS.is_dir():
        return out
    for png in sorted(SHOTS.glob(PREFIX + "*.png")):
        out[png.name] = hashlib.md5(png.read_bytes()).hexdigest()
    return out


def car_present(paths: list[str]) -> tuple[bool, str]:
    """检查整车是否真的渲染出来了 —— 防止"假绿灯"。

    为什么必须查：md5 判据只能证明"两次跑出来的画面一样"，
    证明不了"画面里有车"。如果 scripts/car/ 被误删、整车没生成，
    两次跑出来的都是空场景，md5 照样一致 → 判据会给出 PASS 的假绿灯。
    所以额外检查车漆像素占比（与 verify_cockpit.verify_exterior 同一套阈值）。
    """
    try:
        from PIL import Image
    except ImportError:
        return True, "（未装 Pillow，跳过整车存在性检查）"
    worst = None
    for name in paths:
        p = SHOTS / name
        if not p.exists():
            return False, "%s 不存在" % name
        im = Image.open(p).convert("RGB")
        px = im.load()
        W, H = im.size
        paint = total = 0
        for y in range(0, H, 3):
            for x in range(0, W, 3):
                total += 1
                r, g, b = px[x, y]
                # 车漆：偏暗的红（R 明显高于 G/B，且整体不亮）
                if 70 <= r <= 210 and g < 90 and b < 90 and r - g > 40:
                    paint += 1
        ratio = paint / max(total, 1)
        if worst is None or ratio < worst[1]:
            worst = (name, ratio)
    if worst is None:
        return False, "没有可检查的截图"
    name, ratio = worst
    if ratio < 0.02:
        return False, "%s 的车漆像素仅 %.1f%%（下限 2%%），整车多半没生成" % (name, ratio * 100)
    return True, "整车存在（最低车漆占比 %.1f%%，来自 %s）" % (ratio * 100, name)


def read_manifest() -> dict[str, str]:
    if not MANIFEST.exists():
        return {}
    out = {}
    for ln in MANIFEST.read_text(encoding="utf-8").splitlines():
        ln = ln.strip()
        if not ln or ln.startswith("#"):
            continue
        parts = ln.split()
        if len(parts) >= 2:
            out[parts[-1].lstrip("*")] = parts[0]
    return out


def write_manifest(d: dict[str, str]) -> None:
    lines = [
        "# 车外环绕截图的字节级基线（md5）",
        "#",
        "# 用法：python tools/ext_baseline.py check",
        "# 前提：固定帧步长（--fixed-fps 60）下同一份代码连跑两次截图逐字节一致，",
        "#       所以这里的 md5 可以直接当判据；不匹配即说明画面变了。",
        "#",
        "# 注意：本文件必须放在可入库的位置 —— 截图本体在 projects/HighwayDrive/_shots/",
        "#       里，而该目录被 .gitignore 忽略，一次 git clean -xfd 就会被清掉。",
        "",
    ]
    for name, digest in sorted(d.items()):
        lines.append("%s  %s" % (digest, name))
    MANIFEST.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("action", choices=["refresh", "check", "show"])
    ap.add_argument("--fixed-fps", type=int, default=60)
    args = ap.parse_args()

    if args.action == "show":
        if MANIFEST.exists():
            print(MANIFEST.read_text(encoding="utf-8"))
        else:
            print("[FAIL] 清单不存在：%s" % MANIFEST)
        return 0 if MANIFEST.exists() else 1

    godot = find_godot()
    print("[RUN ] 车外截图（--fixed-fps %d）…" % args.fixed_fps)
    run_exterior(godot, args.fixed_fps)
    cur = collect()
    if not cur:
        print("[FAIL] 没有产出任何 %s*.png" % PREFIX)
        return 1

    if args.action == "refresh":
        ok, detail = car_present(sorted(cur))
        if not ok:
            print("[FAIL] 整车存在性检查未通过：%s" % detail)
            print("       （拒绝把空场景写进基线）")
            return 1
        print("[OK  ] %s" % detail)
        write_manifest(cur)
        print("[OK  ] 已写入基线：%s" % MANIFEST)
        for name, digest in sorted(cur.items()):
            print("       %s  %s" % (digest, name))
        return 0

    # check
    base = read_manifest()
    if not base:
        print("[FAIL] 基线清单为空或不存在：%s（先跑 refresh）" % MANIFEST)
        return 1

    # 先确认整车真的在画面里 —— 否则 md5 一致只是"两个空场景一致"的假绿灯
    ok, detail = car_present(sorted(cur))
    if not ok:
        print("[FAIL] 整车存在性检查未通过：%s" % detail)
        print("       （md5 判据只能证明画面一致，证明不了画面里有车）")
        return 1
    print("[OK  ] %s" % detail)

    fails = []
    for name in sorted(set(base) | set(cur)):
        b, c = base.get(name), cur.get(name)
        if b == c:
            print("[OK  ] %s: %s" % (name, (c or "")[:12]))
        elif b is None:
            fails.append("%s: 新增截图，基线里没有" % name)
        elif c is None:
            fails.append("%s: 本次没产出" % name)
        else:
            fails.append("%s: md5 不一致 基线=%s 当前=%s" % (name, b[:12], c[:12]))
    for f in fails:
        print("[FAIL] %s" % f)
    print("总体结果：", "PASS" if not fails else "FAIL")
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
