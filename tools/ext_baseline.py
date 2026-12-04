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

    # code_sha256 = <源码指纹>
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
import time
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


def code_fingerprint() -> str:
    """当前源码的指纹（**路径 + 内容**一起进哈希）。

    为什么不能只哈希内容
    ------------------
    "新增一个组件文件但内容指纹不变"这种情况必须能被发现 ——
    只哈希内容的话，新增文件不改变已有文件的内容，哈希不变 → 基线会被误认为仍然有效。
    所以每一项都先更新相对路径，再更新文件字节；任何新增/删除/改名都会改变指纹。

    与 tools/ab_exterior.py 的 guard_fingerprint() 同一套算法，
    区别是这里覆盖**整个项目的 .gd**（基线关心的是"任何影响画面的源码变了没有"），
    那边只覆盖守卫清单（那是 A/B 关心"画面是否被污染"）。

    .godot / _shots / _temp 等生成物目录不计入 —— 它们不该影响画面。
    """
    h = hashlib.sha256()
    skip_dirs = {".godot", "_shots", "_temp", ".git", "build"}
    for f in sorted(PROJECT.rglob("*.gd")):
        rel = f.relative_to(PROJECT)
        if any(part in skip_dirs for part in rel.parts):
            continue
        h.update(str(rel).encode("utf-8"))
        h.update(f.read_bytes())
    return h.hexdigest()


def read_manifest() -> tuple[dict[str, str], str]:
    """读清单：返回 (截图 md5 表, 源码指纹)。"""
    shots: dict[str, str] = {}
    code = ""
    if not MANIFEST.exists():
        return shots, code
    for ln in MANIFEST.read_text(encoding="utf-8").splitlines():
        ln = ln.strip()
        if not ln or ln.startswith("#"):
            continue
        if ln.startswith("code_sha256"):
            code = ln.split("=", 1)[1].strip()
            continue
        parts = ln.split()
        if len(parts) >= 2:
            shots[parts[-1].lstrip("*")] = parts[0]
    return shots, code


def write_manifest(d: dict[str, str], code: str) -> None:
    lines = [
        "# 车外环绕截图的字节级基线（md5）",
        "#",
        "# 用法：python tools/ext_baseline.py check",
        "# 前提：固定帧步长（--fixed-fps 60）下同一份代码连跑两次截图逐字节一致，",
        "#       所以这里的 md5 可以直接当判据；不匹配即说明画面变了。",
        "#",
        "# 注意：本文件必须放在可入库的位置 —— 截图本体在 projects/HighwayDrive/_shots/",
        "#       里，而该目录被 .gitignore 忽略，一次 git clean -xfd 就会被清掉。",
        "#",
        "# code_sha256 是刷基线那一刻的源码指纹（路径 + 内容）。",
        "# 它让基线能自证对应的是哪一份代码：源码变了而截图没变，说明这次改动",
        "# 不影响车外画面；源码变了、截图也变了，基线就该刷新。",
        "",
        "code_sha256 = %s" % code,
        "",
    ]
    for name, digest in sorted(d.items()):
        lines.append("%s  %s" % (digest, name))
    MANIFEST.write_text("\n".join(lines) + "\n", encoding="utf-8")


def wait_code_settled(settle_seconds: int = 15) -> tuple[bool, str, str]:
    """等源码静止：连续 settle_seconds 内指纹不变才算稳。

    为什么需要等
    ------------
    刷基线时如果源码正在被改（队友在写新组件），这次刷出来的基线对应的是
    一个"半成品状态"，几分钟后就会失效 —— 本项目实测出现过"3 分钟失效"。
    等指纹稳定再刷，能把这种无效基线挡掉。

    指纹含**路径 + 内容**，所以"新增一个组件文件"也会被认出来（见 code_fingerprint）。
    """
    first = code_fingerprint()
    time.sleep(settle_seconds)
    second = code_fingerprint()
    if first != second:
        return False, first, second
    return True, second, second


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("action", choices=["refresh", "check", "show"])
    ap.add_argument("--fixed-fps", type=int, default=60)
    ap.add_argument(
        "--settle",
        type=int,
        default=15,
        help="refresh 前等待源码静止的秒数（连续指纹不变才算稳）",
    )
    args = ap.parse_args()

    if args.action == "show":
        if MANIFEST.exists():
            print(MANIFEST.read_text(encoding="utf-8"))
        else:
            print("[FAIL] 清单不存在：%s" % MANIFEST)
        return 0 if MANIFEST.exists() else 1

    godot = find_godot()

    if args.action == "refresh":
        # 先等源码静止 —— 否则刷出来的是"半成品状态"的基线，几分钟后就失效
        print("[WAIT] 等源码静止（%d 秒）…" % args.settle)
        settled, code, _ = wait_code_settled(args.settle)
        if not settled:
            print("[FAIL] 源码在这 %d 秒里还在变动，拒绝刷新基线" % args.settle)
            print("       （半成品状态的基线几分钟后就会失效，等队友改完再刷）")
            return 1
        print("[OK  ] 源码已静止，指纹 %s" % code[:12])
        print("[RUN ] 车外截图（--fixed-fps %d）…" % args.fixed_fps)
        run_exterior(godot, args.fixed_fps)
        # 跑完再取一次指纹：截图期间源码若被改，这次基线同样不可信
        code_after = code_fingerprint()
        if code_after != code:
            print("[FAIL] 截图期间源码发生变化，拒绝刷新基线")
            return 1
        cur = collect()
        if not cur:
            print("[FAIL] 没有产出任何 %s*.png" % PREFIX)
            return 1
        ok, detail = car_present(sorted(cur))
        if not ok:
            print("[FAIL] 整车存在性检查未通过：%s" % detail)
            print("       （拒绝把空场景写进基线）")
            return 1
        print("[OK  ] %s" % detail)
        write_manifest(cur, code)
        print("[OK  ] 已写入基线：%s" % MANIFEST)
        for name, digest in sorted(cur.items()):
            print("       %s  %s" % (digest, name))
        return 0

    # check
    base, base_code = read_manifest()
    if not base:
        print("[FAIL] 基线清单为空或不存在：%s（先跑 refresh）" % MANIFEST)
        return 1

    print("[RUN ] 车外截图（--fixed-fps %d）…" % args.fixed_fps)
    run_exterior(godot, args.fixed_fps)
    cur = collect()
    if not cur:
        print("[FAIL] 没有产出任何 %s*.png" % PREFIX)
        return 1

    # 先确认整车真的在画面里 —— 否则 md5 一致只是"两个空场景一致"的假绿灯
    ok, detail = car_present(sorted(cur))
    if not ok:
        print("[FAIL] 整车存在性检查未通过：%s" % detail)
        print("       （md5 判据只能证明画面一致，证明不了画面里有车）")
        return 1
    print("[OK  ] %s" % detail)

    # 源码指纹对照：基线对应的是哪一份代码，一眼就能看出来
    cur_code = code_fingerprint()
    if base_code:
        if cur_code == base_code:
            print("[OK  ] 源码指纹一致（%s）：画面没变，代码也没变" % cur_code[:12])
        else:
            print("[WARN] 源码指纹已变：基线=%s 当前=%s" % (base_code[:12], cur_code[:12]))
            print("       （代码动了。下面的截图若仍逐字节相同，说明这次改动不影响车外画面）")
    else:
        print("[WARN] 清单里没有源码指纹（code_sha256），无法判断基线对应哪一份代码")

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
