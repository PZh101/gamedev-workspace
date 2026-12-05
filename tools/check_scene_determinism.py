#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""场景树确定性回归检查 —— 一条命令跑完「快照 N 次 + 两两比对」。

用法：
    python tools/check_scene_determinism.py                # 跑 2 次并比对
    python tools/check_scene_determinism.py --runs 3        # 跑 3 次，全部两两比对
    python tools/check_scene_determinism.py --level 1       # 用第 1 个关卡
    python tools/check_scene_determinism.py --out-dir <目录>  # 指定快照输出目录
    python tools/check_scene_determinism.py --project <路径>  # 指定项目目录

它做什么
--------
1. 把项目复制到临时目录（**绝不在仓库里原地跑** —— 并发编辑会污染结果，
   这正是「19.01 平均像素差」那个假结论的成因）；
2. 在副本上跑 N 次 dump_scene_state.gd，每次出一份场景树状态快照；
3. 用 compare_scene_state.py 两两比对：
   · 非车辆子树（世界/道路/地形/景观/材质/网格）要求一致（**归一化后**）；
   · 车辆子树的 pitch 用容差判定（容差是给「车辆行为真实漂移」留的闸；
     快照时机确定 → 同一份代码两次运行 Δpitch 实测为 0）；
   · 整车没生成时直接 FAIL，不给「两次完全一致」的假绿灯。

结构归一化（跨版本比对的关键）
------------------------------
组件化重构会**插入容器节点**，Godot 内部实例号也会**整体偏移**，
两者都会让路径字符串变掉，但都不是行为漂移。比对器因此做两级归一化：
  1. 实例号归一化：`@154` → `@#`（`@Node3D@154` ≡ `@Node3D@155`）；
  2. 末段名等价匹配：归一化后仍只在一侧存在的路径按末段节点名配对，
     数据一致 → 判「结构重排（父层级变化）」，**不判失败**；
     配不上或数据不一致 → 判「真实节点增删」，判失败。
纯容器路径（无 MESH/材质/相机/光源载荷）单独增删 → 不判失败。
想把这些也当失败，加 `--strict-struct`。

跨版本比对的两个坑
------------------
1. **`.godot` 缓存必须手动补进副本**：copytree 用 ignore_patterns('.godot')
   会把缓存一起排掉，缺 `global_script_class_cache.cfg` 会报 27 条
   "Could not find type XXX"（不是类真的不存在）。本工具已自动为
   **每一个**源目录（含 --baseline 指向的 OLD 目录）各补一份自己的缓存；
   源目录本身没有缓存时会打印 [WARN] 并给出修法。
2. **比对器版本影响措辞、不影响结论**：同一份差异，`c55853a` 之前报
   「真实节点增删」，`949f21f` 之后报「内容不同 / 同名节点内容不同」，
   **两者都是 FAIL**。引用输出写文档时要连 commit 一起写，或直接写结论。

为什么不用像素比对
------------------
「两次运行截图像素一致」在**不固定帧步长**时不是可用的回归判据：
  · VehicleController._move() 的 pitch 指数平滑器按物理帧数积分，
    而 Main._capture_exterior_shots() 用墙钟 create_timer(0.8) 等待，
    已执行物理帧数每次运行都不同 → 车体微转 ~4e-7 rad → 车身各部件
    位移 ~0.4 微米 → 被 MSAA(4x) 放大成上百个边缘差异像素。
  · AA 采样顺序跨机器 / 驱动 / 引擎版本不保证一致。
  · 差一个像素级差异说明不了「重构是否改变了行为」，
    而结构化快照能精确指出「哪个节点的什么属性变了」。

两路判据互补，不冲突
--------------------
  · 像素判据**固定帧步长后是成立的**：verify_cockpit.py --fixed-fps 60 下
    物理积分完全确定，两次截图逐字节一致（md5 相同），判据可要求 0.00；
  · 但像素答不出「**具体是哪个节点**变了」，结构化快照能精确点名。
    所以重构类改动以本工具为主判据，画面层面的逐字节一致性由像素判据负责。

退出码：0 = 通过；1 = 不通过；2 = 用法错误 / 环境缺失。
"""

import argparse
import itertools
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parent.parent
DEFAULT_PROJECT = WORKSPACE / "projects" / "HighwayDrive"
ENGINE_DIR = WORKSPACE / "engine" / "godot-4.2.2-stable"

# Godot 的 --script 只认 res:// 路径或绝对路径；
# 这里把 dump 脚本复制进项目副本根目录，用绝对路径调用。
DUMP_SCRIPT = WORKSPACE / "tools" / "dump_scene_state.gd"
COMPARE_SCRIPT = WORKSPACE / "tools" / "compare_scene_state.py"
# 比对器自己的合成回归测试（不依赖 Godot，秒级）。
# 它是本脚本的前置闸门：比对器一旦退化（对任意差异都给 PASS），
# 本脚本就会把任何跨版本比较都判成一致 —— 那是最难察觉的假绿灯。
SELFTEST_SCRIPT = WORKSPACE / "tools" / "test_compare_scene_state.py"


def find_godot() -> Path:
    for name in ("Godot_v4.2.2-stable_win64_console.exe", "Godot_v4.2.2-stable_win64.exe"):
        p = ENGINE_DIR / name
        if p.exists():
            return p
    hits = sorted(ENGINE_DIR.glob("Godot_*_win64_console.exe"))
    if hits:
        return hits[0]
    print(f"[FAIL] 找不到 Godot 可执行文件（{ENGINE_DIR}）")
    sys.exit(2)


def run_once(godot: Path, proj: Path, dump_script: Path, out_path: Path,
             level: int) -> int:
    """在项目副本上跑一次快照。返回进程退出码。"""
    cmd = [
        str(godot),
        "--path", str(proj),
        "--headless",
        "--script", str(dump_script),
        "--", "--level", str(level), "--out", str(out_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True,
                          encoding="utf-8", errors="replace")
    err = (proc.stderr or "") + (proc.stdout or "")
    parse_errors = err.count("Parse Error")
    if parse_errors:
        print(f"[FAIL] 本次运行出现 {parse_errors} 条 Parse Error —— "
              f"场景可能没生成完整，结果不可信。")
        for line in err.splitlines():
            if "Parse Error" in line or "Compile Error" in line:
                print("   " + line.strip()[:180])
        print("   （对照：这类中间态曾让两次截图「完全一致」，差异像素飙到 379907）")
    return proc.returncode


def selftest_gate() -> bool:
    """前置闸门：先证明比对器**抓得住差异**，再用它下结论。

    为什么必须先跑：比对器若退化（布尔误传成函数 → 子树键集恒空），
    会对任意两份快照都输出「节点数 A=0 B=0 | 内容不同=0」并判 PASS。
    那种情况下本脚本给出的「确定性达标」是**空断言**，
    而它恰恰是用得最勤的那条判据 —— 所以必须先自证判据有效。

    用例是合成的、不依赖 Godot、秒级完成，代价可忽略。
    """
    if not SELFTEST_SCRIPT.exists():
        print("[WARN] 找不到比对器自测脚本 %s，跳过前置闸门"
              % SELFTEST_SCRIPT.name)
        return True
    proc = subprocess.run([sys.executable, str(SELFTEST_SCRIPT)],
                          capture_output=True, text=True,
                          encoding="utf-8", errors="replace", timeout=180)
    out = (proc.stdout or "") + (proc.stderr or "")
    if proc.returncode != 0:
        print("[FAIL] 比对器自测未通过 —— 判据本身已失效，"
              "此时的「一致」结论不可信：")
        for line in out.splitlines():
            print("   " + line.strip()[:160])
        return False
    for line in out.splitlines():
        if line.startswith("==="):
            print("   " + line.strip())
    return True


def compare(a: Path, b: Path, pitch_tol: float, strict_struct: bool = False) -> bool:
    cmd = [sys.executable, str(COMPARE_SCRIPT), str(a), str(b),
           "--pitch-tol", str(pitch_tol)]
    if strict_struct:
        cmd.append("--strict-struct")
    proc = subprocess.run(cmd, capture_output=True, text=True,
                          encoding="utf-8", errors="replace")
    out = (proc.stdout or "") + (proc.stderr or "")
    if not out.strip():
        # 比对子进程一个字都没输出 → 它没跑起来（解释器异常 / 被杀 / 脚本路径失效）。
        # 必须显式报错，不能只给一个沉默的 FAIL。
        print("[ERROR] 比对子进程无任何输出（退出码 %s），无法判定。" % proc.returncode)
        print("        快照 A: %s" % a)
        print("        快照 B: %s" % b)
        print("        比对器: %s" % COMPARE_SCRIPT)
        return False
    print(out.rstrip())
    return proc.returncode == 0


def snapshot(godot: Path, project: Path, tmp_root: Path, tag: str,
             level: int) -> Path:
    """把项目复制到临时目录、跑一次快照，返回快照路径。

    注意：copytree 会把 .godot 整个排除（它是缓存，不是源码），
    所以必须**单独把 global_script_class_cache.cfg 补回副本**。
    缺了它，Godot 报的是 "Could not find type XXX in the current scope"
    （实测 27 条 Parse Error），而不是「类真的不存在」。

    这个副本是从**它自己的源目录**取缓存的 —— 所以 `--baseline` 指向的
    OLD 目录会用 OLD 自己的 .godot 缓存，不会错用 NEW 的。
    """
    proj = tmp_root / ("proj_" + tag)
    out_dir = tmp_root / ("dumps_" + tag)
    out_dir.mkdir(parents=True, exist_ok=True)
    shutil.copytree(project, proj, ignore=shutil.ignore_patterns(".godot"))
    cache = project / ".godot" / "global_script_class_cache.cfg"
    if cache.exists():
        (proj / ".godot").mkdir(parents=True, exist_ok=True)
        shutil.copy2(cache, proj / ".godot" / "global_script_class_cache.cfg")
    else:
        print("[WARN] %s 源目录缺少 %s —— 副本里会缺 class 缓存，"
              "Godot 可能报大量 'Could not find type XXX'。"
              % (tag, cache))
        print("       修法：把源目录的 .godot/global_script_class_cache.cfg "
              "复制到副本的 .godot/ 下（copytree 时用 "
              "ignore_patterns('.godot') 会把它一起排掉）。")

    dump_script = proj / "_dump_scene_state.gd"
    shutil.copy2(DUMP_SCRIPT, dump_script)

    out = out_dir / "dump.txt"
    print("--- 快照 %s（%s）---" % (tag, project))
    rc = run_once(godot, proj, dump_script, out, level)
    if rc != 0 or not out.exists():
        print("[FAIL] %s 快照失败（退出码 %d）" % (tag, rc))
        sys.exit(1)
    print("快照: %s" % out)
    return out


def main() -> int:
    ap = argparse.ArgumentParser(
        description="场景树确定性回归检查（结构化快照，非像素比对）")
    ap.add_argument("--runs", type=int, default=2, help="跑几次快照（默认 2，最少 2）")
    ap.add_argument("--level", type=int, default=0, help="用第几个关卡（默认 0）")
    ap.add_argument("--project", type=Path, default=DEFAULT_PROJECT, help="项目目录")
    ap.add_argument("--baseline", type=Path, default=None,
                    help="基线项目目录（OLD 版本）。给了就做「OLD vs NEW」跨版本比对，"
                         "而不是同一项目跑两次")
    ap.add_argument("--out-dir", type=Path, default=None, help="快照输出目录")
    ap.add_argument("--pitch-tol", type=float, default=1e-6, help="pitch 容差（弧度）")
    ap.add_argument("--strict-struct", action="store_true",
                    help="结构重排 / 空容器节点增删也算失败（默认不算）")
    ap.add_argument("--keep", action="store_true", help="保留临时副本与快照")
    args = ap.parse_args()

    if args.runs < 2 and args.baseline is None:
        print("[FAIL] --runs 至少为 2（单次快照无法比对），或用 --baseline 做跨版本比对")
        return 2
    if not args.project.exists():
        print(f"[FAIL] 项目目录不存在: {args.project}")
        return 2
    if args.baseline is not None and not args.baseline.exists():
        print(f"[FAIL] 基线目录不存在: {args.baseline}")
        return 2
    if not DUMP_SCRIPT.exists():
        print(f"[FAIL] 找不到 dump 脚本: {DUMP_SCRIPT}")
        return 2

    print("=== 比对器自测（前置闸门）===")
    if not selftest_gate():
        print("\n=== 总判定: FAIL（比对器自测未通过，判据无效）===")
        return 1
    print()

    godot = find_godot()
    tmp_root = Path(tempfile.mkdtemp(prefix="hd_scene_state_"))

    print("=== 场景树确定性回归检查 ===")
    print("引擎: %s" % godot.name)
    print("临时目录: %s" % tmp_root)
    print()

    try:
        if args.baseline is not None:
            # 跨版本比对：OLD 一次 vs NEW 一次。
            # 这才是「重构有没有改变行为」的正确问法。
            old_snap = snapshot(godot, args.baseline, tmp_root, "OLD", args.level)
            new_snap = snapshot(godot, args.project, tmp_root, "NEW", args.level)
            print()
            print("=== 比对 OLD vs NEW（跨版本）===")
            ok = compare(old_snap, new_snap, args.pitch_tol, args.strict_struct)
            print()
            print("=== 总判定: %s ===" % ("PASS" if ok else "FAIL"))
            if not ok:
                print("提示：非车辆子树的差异说明重构确实改变了世界生成，")
                print("      必须逐条解释；这比像素比对精确得多 —— 它直接指出哪个节点变了。")
            return 0 if ok else 1

        # 同项目跑 N 次，两两比对。
        snaps = []
        for i in range(1, args.runs + 1):
            print("--- 运行 %d/%d ---" % (i, args.runs))
            s = snapshot(godot, args.project, tmp_root, "run%d" % i, args.level)
            snaps.append(s)

        print()
        all_ok = True
        for a, b in itertools.combinations(snaps, 2):
            print("=== 比对 %s vs %s ===" % (a.name, b.name))
            if not compare(a, b, args.pitch_tol, args.strict_struct):
                all_ok = False
            print()

        print("=== 总判定: %s ===" % ("PASS" if all_ok else "FAIL"))
        if not all_ok:
            print("提示：若差异集中在「非车辆子树」，说明重构确实改变了世界生成；")
            print("      若只出现在「车辆子树」，那是已知的 pitch 抖动噪声，")
            print("      用 --verbose 看明细确认是否只是 global_transform 的传导。")
        return 0 if all_ok else 1
    finally:
        if args.keep or args.out_dir:
            print("（已保留临时目录: %s）" % tmp_root)
        else:
            shutil.rmtree(tmp_root, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
