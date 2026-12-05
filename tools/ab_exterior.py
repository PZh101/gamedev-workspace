#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""车外截图 OLD/NEW 交错 A/B 像素比对（重构等价性最终验收）。

用法：
    python tools/ab_exterior.py --rounds new old new old
    python tools/ab_exterior.py --rounds new old new old --keep

流程：
    1. 每轮把 scripts/RoadSystem.gd 换成对应版本（new=拆分后装配器 / old=拆分前单体）；
    2. 跑一次 `--exterior-shot`，把 5 张 ext_*.png 拷到独立目录；
    3. 每一轮前后对"不该变"的源码（car/ cockpit/ CarBody.gd CockpitCamera.gd
       Main.gd VehicleController.gd TerrainSystem.gd）取 md5 指纹，
       一旦变化就把该轮标记为 CONTAMINATED（本轮数据作废）；
    4. 全部轮次结束后用 compare_shots.py 逐像素比对：
         old vs new  →  重构引入的差异
         new vs new  →  同代码重跑噪声底（判据：old-vs-new 不高于它）
    5. 无论成败，最后一定把 scripts/RoadSystem.gd 还原成 new 版本。

注意：old 版本需要一份**拆分前**的 RoadSystem.gd。
    默认用 `--old-ref auto` 自动定位：在 git 历史里找"最近一个还没有引用
    RoadContext / RoadConstants / RoadRandom 的 RoadSystem.gd"，
    即重构前那份单体版。也可显式指定 `--old-ref <commit>`。
    自动补回 gp-2 修过的 `_shuffle_with_rng` 确定性洗牌补丁。

    ★ 为什么必须"定位"而不是直接取 git HEAD：
      重构结果一旦被提交，HEAD 里存的就是拆分后的装配器了。
      直接 `git show HEAD:...` 会把 NEW 当成 OLD 拿来比 —— A/B 退化成
      NEW vs NEW，两边必然逐字节一致，判据给出 PASS 的假绿灯。
      所以这里除了定位，还会在运行前断言 old 与 new 确实不是同一份代码。
"""
import argparse
import hashlib
import shutil
import subprocess
import sys
import time
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parent.parent
PROJECT = WORKSPACE / "projects" / "HighwayDrive"
ROAD_SYS = PROJECT / "scripts" / "RoadSystem.gd"
SHOTS = PROJECT / "_shots"
ENGINE_DIR = WORKSPACE / "engine" / "godot-4.2.2-stable"
OLD_SRC = WORKSPACE / "_tmp_old_road.gd"

# 拆分后的装配器会用到的组件符号。单体版一个都不该有 ——
# 用它来区分"重构前"与"重构后"，以及识别 NEW/OLD 取反了的假绿灯。
COMPONENT_MARKERS = ("RoadContext", "RoadConstants", "RoadRandom", "RoadSurface")

# 这些文件一旦在本轮 A/B 期间变动，截图就不再可比（整车/相机/地形都会变）
GUARD_FILES = [
    "scripts/car",
    "scripts/cockpit",
    "scripts/CarBody.gd",
    "scripts/CockpitCamera.gd",
    "scripts/Main.gd",
    "scripts/VehicleController.gd",
    "scripts/TerrainSystem.gd",
]

SHUF_HELPER = """
## 确定性洗牌：Godot 4 的 Array.shuffle() 走全局 RNG 且不接受种子参数，
## 这里用本地 RNG 驱动 Fisher-Yates，保证同一 seed 下顺序可复现。
func _shuffle_with_rng(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
"""


def find_godot() -> Path:
    for name in (
        "Godot_v4.2.2-stable_win64_console.exe",
        "Godot_v4.2.2-stable_win64.exe",
    ):
        cand = ENGINE_DIR / name
        if cand.exists():
            return cand
    raise SystemExit(f"[FAIL] 找不到引擎：{ENGINE_DIR}")


def guard_fingerprint() -> str:
    """对不该变的源码取指纹（路径 + 内容哈希）。"""
    h = hashlib.sha256()
    for rel in GUARD_FILES:
        p = PROJECT / rel
        if p.is_dir():
            for f in sorted(p.rglob("*.gd")):
                h.update(str(f.relative_to(PROJECT)).encode("utf-8"))
                h.update(f.read_bytes())
        elif p.exists():
            h.update(rel.encode("utf-8"))
            h.update(p.read_bytes())
    return h.hexdigest()


def _git_show(rel: str, ref: str) -> str:
    proc = subprocess.run(
        ["git", "show", f"{ref}:{rel}"],
        cwd=str(WORKSPACE),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or f"git show {ref}:{rel} 失败")
    return proc.stdout


def find_old_ref() -> str:
    """在 git 历史里定位"重构前"那份单体 RoadSystem.gd 所在的 commit。

    判据：那份文件里**不应**出现任何组件符号（RoadContext 等）。
    从新到旧遍历历史，取第一个满足条件的 commit。
    """
    rel = "projects/HighwayDrive/scripts/RoadSystem.gd"
    proc = subprocess.run(
        ["git", "log", "--format=%H", "--", rel],
        cwd=str(WORKSPACE),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        raise SystemExit("[FAIL] 读 git log 失败：%s" % proc.stderr.strip())
    refs = [ln.strip() for ln in proc.stdout.splitlines() if ln.strip()]
    if not refs:
        raise SystemExit("[FAIL] git 历史里找不到 %s" % rel)
    for ref in refs:
        try:
            raw = _git_show(rel, ref)
        except RuntimeError:
            continue
        if not any(m in raw for m in COMPONENT_MARKERS):
            return ref
    raise SystemExit(
        "[FAIL] git 历史里找不到重构前的单体 RoadSystem.gd —— "
        "所有历史版本都引用了组件符号，A/B 无法进行"
    )


def build_old_source(old_ref: str = "auto") -> tuple[str, str]:
    """取重构前的单体 RoadSystem.gd，并补上 shuffle 补丁。

    返回 (源码文本, 实际使用的 ref)。
    """
    if old_ref == "auto":
        old_ref = find_old_ref()
    rel = "projects/HighwayDrive/scripts/RoadSystem.gd"
    try:
        raw = _git_show(rel, old_ref)
    except RuntimeError as exc:
        raise SystemExit("[FAIL] 取不到 %s 的 %s 版本：%s" % (rel, old_ref, exc))
    if any(m in raw for m in COMPONENT_MARKERS):
        raise SystemExit(
            "[FAIL] %s 里的 RoadSystem.gd 引用了组件符号（%s），"
            "它是重构**后**的装配器，不能当 OLD 用" % (old_ref, "/".join(COMPONENT_MARKERS))
        )
    if "_shuffle_with_rng" not in raw:
        # 把 helper 插到最后一个函数之前，并改写调用点
        raw = raw.replace("combos.shuffle()", "_shuffle_with_rng(combos, _make_rng(31))")
        idx = raw.rfind("func ")
        raw = raw[:idx] + SHUF_HELPER + "\n" + raw[idx:]
    # 缓存按 ref 命名，避免换了 ref 却读到上一轮的旧缓存
    cache = WORKSPACE / ("_tmp_old_road_%s.gd" % old_ref[:8])
    cache.write_bytes(raw.encode("utf-8"))
    return raw, old_ref


def car_present(names: list[str]) -> tuple[bool, str]:
    """检查整车是否真的渲染出来了 —— 防止"假绿灯"。

    md5/像素判据只能证明"两次跑出来的画面一样"，证明不了"画面里有车"。
    scripts/car/ 若被误删、整车没生成，两次跑出来的都是空场景，
    逐字节一致照样成立 → 判据会给出 PASS 的假绿灯。
    这里额外查车漆像素占比（与 verify_cockpit.verify_exterior 同一套阈值）。
    """
    try:
        from PIL import Image
    except ImportError:
        return True, "（未装 Pillow，跳过整车存在性检查）"
    worst = None
    for name in names:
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


def swap_road_system(variant: str, old_text: str) -> None:
    # ★ 用 write_bytes 而不是 write_text：
    #   write_text 在 Windows 上默认文本模式，会把 "\n" 转成 "\r\n"。
    #   换文件时悄悄改掉行尾，会让源码指纹漂移，也会让 git diff 变得不可读。
    if variant == "new":
        shutil.copyfile(WORKSPACE / "_ab_new_road.gd", ROAD_SYS)
    else:
        ROAD_SYS.write_bytes(old_text.encode("utf-8"))


def run_exterior(godot: Path, fixed_fps: int = 0) -> str:
    cmd = [
        str(godot),
        "--path",
        str(PROJECT),
        "--resolution",
        "1280x720",
    ]
    if fixed_fps > 0:
        # 固定每帧步长 → 物理积分确定 → 车辆位置/相机位姿确定，
        # 从而消除"同代码重跑"的亚像素抖动，让像素比对能真正归零
        cmd += ["--fixed-fps", str(fixed_fps)]
    cmd += [
        "--",
        "--auto-start",
        "0",
        "--exterior-shot",
    ]
    proc = subprocess.run(
        cmd,
        cwd=str(WORKSPACE),
        capture_output=True,
        text=True,
        timeout=300,
        encoding="utf-8",
        errors="replace",
    )
    return (proc.stdout or "") + "\n" + (proc.stderr or "")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rounds", nargs="+", default=["new", "old", "new", "old"])
    ap.add_argument("--out", default=str(WORKSPACE / "_ab_exterior"))
    ap.add_argument("--keep", action="store_true")
    ap.add_argument(
        "--fixed-fps",
        type=int,
        default=0,
        help="固定帧步长（如 60）消除同代码重跑的亚像素抖动，让像素比对可归零",
    )
    ap.add_argument(
        "--old-ref",
        default="auto",
        help=(
            "重构前的单体 RoadSystem.gd 所在的 commit，"
            "默认 auto = 自动定位（git 历史里最后一个不含组件符号的版本）"
        ),
    )
    args = ap.parse_args()

    godot = find_godot()
    out_root = Path(args.out)
    if out_root.exists():
        shutil.rmtree(out_root)
    out_root.mkdir(parents=True)

    # 备份当前（new）RoadSystem.gd，并准备 old 版本
    # ★ 全程按**字节**操作：read_text() 会把 CRLF 归一成 LF，
    #   还原时磁盘字节就变了（源码指纹漂移 + git diff 不可读）。
    new_bytes = ROAD_SYS.read_bytes()
    new_text = new_bytes.decode("utf-8")
    (WORKSPACE / "_ab_new_road.gd").write_bytes(new_bytes)
    old_text, old_ref = build_old_source(args.old_ref)

    # ★ 防假绿灯断言：new 与 old 必须是两份不同的代码。
    #   如果它们一模一样（多半是 old_ref 选错，取到了重构后的版本），
    #   后面 old vs new 必然逐字节一致 → 判据会给 PASS 的假绿灯。
    if old_text.strip() == new_text.strip():
        raise SystemExit(
            "[FAIL] 取到的 OLD 与当前 NEW 是同一份代码 —— A/B 会退化成 NEW vs NEW，"
            "必然给出 PASS 的假绿灯。请用 --old-ref 指定重构前的 commit。"
        )
    print(
        "[AB ] OLD=%s（%d 行）  NEW=当前工作区（%d 行）"
        % (old_ref[:8], len(old_text.splitlines()), len(new_text.splitlines()))
    )

    results = []
    try:
        for idx, variant in enumerate(args.rounds, 1):
            before = guard_fingerprint()
            swap_road_system(variant, old_text)
            # 清掉上一轮残留，保证本轮目录里只有本轮产出
            if SHOTS.is_dir():
                for png in SHOTS.glob("ext_*.png"):
                    png.unlink()
            t0 = time.time()
            log = run_exterior(godot, args.fixed_fps)
            after = guard_fingerprint()
            contaminated = before != after

            errs = [
                ln
                for ln in log.splitlines()
                if "SCRIPT ERROR" in ln or "Parse Error" in ln or "add_child() failed" in ln
            ]
            dest = out_root / f"run{idx}_{variant}"
            dest.mkdir(parents=True, exist_ok=True)
            got = []
            for png in sorted(SHOTS.glob("ext_*.png")):
                shutil.copyfile(png, dest / png.name)
                got.append(png.name)

            # 整车存在性检查：防止"整车没生成 → 两轮空场景逐字节一致 → 假绿灯"
            car_ok, car_detail = car_present(got)
            if not car_ok:
                contaminated = True
                errs.append("整车存在性检查未通过：%s" % car_detail)

            results.append(
                {
                    "idx": idx,
                    "variant": variant,
                    "shots": got,
                    "errors": errs,
                    "contaminated": contaminated,
                    "secs": round(time.time() - t0, 1),
                }
            )
            print(
                f"[AB ] run{idx} {variant}: {len(got)} 张, 用时 {results[-1]['secs']}s, "
                f"脚本错误 {len(errs)}, 源码被改动={'是' if contaminated else '否'}"
            )
            for e in errs[:3]:
                print(f"        ! {e.strip()[:120]}")
    finally:
        # 无论成败都还原成 new（按原始字节写回，行尾一个字节都不动）
        ROAD_SYS.write_bytes(new_bytes)
        (WORKSPACE / "_ab_new_road.gd").unlink(missing_ok=True)

    print("\n=========== A/B 汇总 ===========")
    for r in results:
        print(
            f"run{r['idx']} {r['variant']}: {len(r['shots'])} 张 "
            f"错误 {len(r['errors'])} 污染 {r['contaminated']}"
        )

    # 像素比对
    compare = WORKSPACE / "tools" / "compare_shots.py"
    pairs = []
    olds = [r for r in results if r["variant"] == "old"]
    news = [r for r in results if r["variant"] == "new"]
    for i, o in enumerate(olds):
        if i < len(news):
            pairs.append(("OLD vs NEW", o, news[i]))
    for i in range(1, len(news)):
        pairs.append(("NEW vs NEW(噪声底)", news[0], news[i]))
    for i in range(1, len(olds)):
        pairs.append(("OLD vs OLD(噪声底)", olds[0], olds[i]))

    print("\n=========== 像素比对 ===========")
    worst = {}
    for label, a, b in pairs:
        da = out_root / f"run{a['idx']}_{a['variant']}"
        db = out_root / f"run{b['idx']}_{b['variant']}"
        print(f"\n--- {label}: {da.name} vs {db.name} ---")
        proc = subprocess.run(
            [sys.executable, str(compare), str(da), str(db)],
            cwd=str(WORKSPACE),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        print(proc.stdout.strip())
        for ln in proc.stdout.splitlines():
            if "最大平均像素差" in ln:
                worst[label] = float(ln.split("=")[-1])

    print("\n=========== 结论 ===========")
    for k, v in worst.items():
        print(f"{k}: 最大平均像素差 {v:.4f}")

    if not args.keep:
        shutil.rmtree(out_root, ignore_errors=True)
        print(f"\n（已清理 {out_root}，加 --keep 可保留截图）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
