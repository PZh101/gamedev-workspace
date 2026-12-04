#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""compare_scene_state.py 的合成回归测试（不需要跑 Godot，秒级完成）。

用途
----
这组用例是为**防止假绿灯复发**而固化的。2025-12 那次事故里，比对器把
「要比哪棵子树」的布尔参数误传成了函数，导致子树键集恒空 —— **对任意差异
都输出「节点数 A=0 B=0 | 内容不同=0」并判 PASS**。那版代码入库了，且被
当作「跨版本等价」的证据用了一段时间。

只有靠「两份**不同**的快照」才能暴露这类问题：跑「同项目两次」永远是
PASS，测不出判据是否有检测能力。所以这里全部用合成快照，逐条断言退出码。

用法：
    python tools/test_compare_scene_state.py
    python tools/test_compare_scene_state.py --verbose

退出码：0 = 全部用例通过；1 = 有用例失败。
"""

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

COMPARE_SCRIPT = Path(__file__).resolve().parent / "compare_scene_state.py"

XF = ("  XFORM O=0.000000000|0.000000000|0.000000000 X=1.000000000|0.000000000|0.000000000"
      " Y=0.000000000|1.000000000|0.000000000 Z=0.000000000|0.000000000|1.000000000"
      " S=1.000000000")
VEH = ("  VEH pitch=0.000000000 yaw=0.000000000 speed=0.000000000 dist=0.000000000"
       " steer=0.000000000")

HEAD = """# highwaydrive scene state dump
# level_index=0
# vehicle_root=Main/Vehicle
# decimals=9
#
"""


def mesh(vhash: str) -> str:
    return ("  MESH res= surfaces=1 s0 v=90601/%s n=90601/2243385214 uv=0/4100093049"
            " i=540000/262967486 s0 mat=std a=1.000000/1.000000/1.000000/1.000000"
            " r=1.000000 m=0.000000 t=0 cull=2 shade=1 override=<null>" % vhash)


def dump(vhash="1590400048", builder=False, sign_id=154, with_car=True,
         veh_pitch="0.000000000") -> str:
    """生成一份合成快照。

    builder=True  → 组件化后的层级（TerrainMeshBuilder/TerrainMesh）
    sign_id       → RoadSigns 下自动命名节点的实例号（测实例号偏移）
    with_car      → 是否生成整车（CarBody）；False 用来测「整车没生成」
    veh_pitch     → 车辆 pitch（用来测 XFORM 传导）
    """
    s = HEAD
    s += "NODE . | Node3D\n" + XF + "\n"
    s += "NODE RoadSystem | Node3D\n" + XF + "\n"
    s += "NODE RoadSystem/TerrainSystem | Node3D\n" + XF + "\n"
    if builder:
        s += "NODE RoadSystem/TerrainSystem/@Node3D@153 | Node3D\n" + XF + "\n"
        s += "NODE RoadSystem/TerrainSystem/TerrainMeshBuilder | Node3D\n" + XF + "\n"
        s += ("NODE RoadSystem/TerrainSystem/TerrainMeshBuilder/TerrainMesh"
              " | MeshInstance3D\n" + XF + "\n" + mesh(vhash) + "\n")
    else:
        s += ("NODE RoadSystem/TerrainSystem/TerrainMesh | MeshInstance3D\n"
              + XF + "\n" + mesh(vhash) + "\n")
    s += "NODE RoadSystem/RoadSigns/@Node3D@%d | Node3D\n" % sign_id + XF + "\n"
    s += "NODE Vehicle | Node3D\n" + XF + "\n"
    if with_car:
        s += ("NODE Vehicle/CarBody | Node3D\n" + XF + "\n"
              + VEH.replace("pitch=0.000000000", "pitch=" + veh_pitch) + "\n")
    return s


def run_compare(x: Path, y: Path, extra=()):
    r = subprocess.run([sys.executable, str(COMPARE_SCRIPT), str(x), str(y), *extra],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    return r.returncode, (r.stdout or "") + (r.stderr or "")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    tmp = Path(tempfile.mkdtemp(prefix="gp5_selftest_"))
    files = {}

    def mk(name, text):
        p = tmp / (name + ".txt")
        p.write_text(text, encoding="utf-8", newline="\n")
        files[name] = p
        return p

    base = mk("base", dump())
    inst_shift = mk("inst_shift", dump(sign_id=155))
    builder = mk("builder", dump(builder=True))
    builder_shift = mk("builder_shift", dump(builder=True, sign_id=155))
    changed = mk("changed", dump(vhash="999999999"))
    changed_builder = mk("changed_builder", dump(vhash="999999999", builder=True))
    no_car = mk("no_car", dump(with_car=False))
    pitch_ok = mk("pitch_ok", dump(veh_pitch="0.000000400"))
    pitch_bad = mk("pitch_bad", dump(veh_pitch="0.000004000"))

    cases = [
        # (说明, 快照A, 快照B, 额外参数, 期望退出码, 期望输出里应出现的关键字)
        ("完全相同 → PASS", base, base, (), 0, "内容不同=0"),
        ("实例号偏移 @154→@155 → PASS", base, inst_shift, (), 0, "内容不同=0"),
        ("组件化插入容器 → PASS（结构重排）", base, builder, (), 0, "结构重排"),
        ("组件化 + 实例号偏移 → PASS", base, builder_shift, (), 0, "结构重排"),
        ("顶点哈希改一位（同路径）→ FAIL", base, changed, (), 1, "[内容不同]"),
        ("组件化 + 顶点哈希改一位 → FAIL（同名节点内容不同）", base, changed_builder,
         (), 1, "同名节点内容不同"),
        ("组件化后顶点哈希改一位（同路径）→ FAIL", builder, changed_builder,
         (), 1, "[内容不同]"),
        ("结构重排在 strict 模式 → FAIL", base, builder, ("--strict-struct",), 1, "结构重排"),
        ("整车没生成 → FAIL（防全绿假象）", base, no_car, (), 1, "整车未生成"),
        ("pitch 抖动 4e-7（容差内）→ PASS", base, pitch_ok, (), 0, "pitch 偏差在容差内"),
        ("pitch 真实漂移 4e-6（超容差）→ FAIL", base, pitch_bad, (), 1, "pitch 偏差超出容差"),
    ]

    failed = 0
    for desc, x, y, extra, want, keyword in cases:
        code, out = run_compare(x, y, extra)
        ok = (code == want) and (keyword in out)
        print("%s %-40s 期望退出码 %d，实际 %d" % ("✅" if ok else "❌", desc, want, code))
        if not ok:
            failed += 1
            print("      期望输出包含: %s" % keyword)
            for l in out.splitlines():
                print("      | " + l.strip()[:150])
        elif args.verbose:
            for l in out.splitlines():
                if any(k in l for k in ("节点数", "结构重排", "空容器", "内容不同", "判定", "整车")):
                    print("      | " + l.strip()[:150])

    print()
    print("=== 自检: %s（%d/%d 通过）===" % ("PASS" if failed == 0 else "FAIL",
                                        len(cases) - failed, len(cases)))
    if failed:
        print("临时目录保留在: %s" % tmp)
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
