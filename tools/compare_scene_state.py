#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""比对两份场景树状态快照，判定重构是否改变了世界生成结果。

用法：
    python tools/compare_scene_state.py <快照A> <快照B> [选项]

为什么需要这个
--------------
「两次运行截图像素一致」在**不固定帧步长**时不是可用的重构回归判据：
  · VehicleController._move() 的 pitch 指数平滑器按物理帧数积分，
    而 Main._capture_exterior_shots() 用墙钟 create_timer(0.8) 等待，
    已执行物理帧数每次运行都不同 → 车体微转 ~4e-7 rad → 车身各部件
    位移 ~0.4 微米 → 被 MSAA(4x) 放大成上百个边缘差异像素。
    这个抖动源在不修改生产代码的前提下消不掉。
  · AA 采样顺序跨机器 / 驱动 / 引擎版本不保证一致。
  · 上游任何一次解析错误导致整车没生成时，两次运行反而「完全一致」，
    给出全绿假象（实测差异像素会从几百飙到 379907）。

两路判据互补，不冲突：
  · 像素判据**固定帧步长后是成立的** —— verify_cockpit.py --fixed-fps 60
    下物理积分完全确定，两次截图逐字节一致（md5 相同），判据可要求 0.00；
  · 但像素答不出「**具体是哪个节点**变了」，结构化快照能精确点名。
    所以重构类改动以结构化快照为主判据，画面逐字节一致性由像素判据负责。

结构归一化（跨版本比对的关键）
------------------------------
组件化重构会在场景树里**插入容器节点**，Godot 的内部实例号也会**整体偏移**，
两者都会让「路径字符串」变掉，但**都不是行为漂移**。本工具因此做两级归一化：

  1. **实例号归一化**：路径里的 `@154` → `@#`
     （例：`RoadSystem/RoadSigns/@Node3D@154` ≡ `.../@Node3D@155`）
  2. **末段名等价匹配**：归一化后仍只在一侧存在的节点，按**末段节点名**配对。
     配对成功且数据指纹完全一致 → 判为「结构重排（父层级变化）」，
     属于组件化的必然结果，**不判 FAIL**；
     配对不上、或数据指纹不一致 → 判为「真实节点增删」，**判 FAIL**。

  · 纯容器节点（没有任何 MESH/MMESH/CAM/LIGHT/SUBVP 数据）单独增删
    → 判为「空容器节点增删」，**不判 FAIL**（它不产生任何可见效果）。
  · 想把这些也当失败，用 `--strict-struct`。

判定规则
--------
  · 非车辆子树（世界 / 道路 / 地形 / 景观 / 材质 / 网格）
    → 要求一致（逐节点比对，归一化后）。
  · 车辆子树 → pitch 用 |Δpitch| 容差判定。
    快照时机是「世界生成完成那一帧」，物理帧数确定，
    所以同一份代码两次运行的 Δpitch 实测为 0；
    容差是给「车辆行为真的轻微漂移了」留的闸
    （例：pitch 收敛速率 exp(-8.0*dt) → exp(-6.0*dt)，实测 Δpitch = 4.07e-3 rad，
    远超容差，工具立刻 FAIL）。
  · 车辆子树里若整车没生成（CarBody 缺失）→ 直接 FAIL，不给假绿灯。

选项：
    --pitch-tol R    pitch 允许的绝对偏差（弧度），默认 1e-6
    --strict-struct  结构重排 / 空容器增删也算失败（默认不算）
    --verbose        打印每个差异节点的明细
    --max-report N   最多打印 N 条差异明细，默认 20

退出码：0 = 判定通过；1 = 判定不通过；2 = 用法错误 / 文件缺失。
"""

import argparse
import re
import sys
from pathlib import Path

VEHICLE_PREFIX = "Vehicle"
CAR_BODY_NAME = "CarBody"

NODE_RE = re.compile(r"^NODE (\S+) \| (\S+)")
VEH_RE = re.compile(
    r"^\s*VEH pitch=([-\d.]+) yaw=([-\d.]+) speed=([-\d.]+) dist=([-\d.]+) steer=([-\d.]+)"
)
# Godot 内部实例号：@Node3D@154 → @Node3D@#
INST_RE = re.compile(r"@\d+")
# 可见载荷行：有这些行才算「有渲染效果」的节点
PAYLOAD_PREFIXES = ("MESH", "MMESH", "CAM", "LIGHT", "SUBVP")


def norm_path(path: str) -> str:
    """实例号归一化：@Node3D@154 → @Node3D@#。"""
    return INST_RE.sub("@#", path)


def leaf(path: str) -> str:
    """末段节点名（归一化后），用于「父层级变了」的等价匹配。"""
    return path.rsplit("/", 1)[-1]


def is_vehicle(path: str) -> bool:
    return path == VEHICLE_PREFIX or path.startswith(VEHICLE_PREFIX + "/")


def payload_of(lines) -> str:
    """节点的可见载荷指纹（MESH/MMESH/CAM/LIGHT/SUBVP 行）。空串 = 纯容器。"""
    kept = [l.strip() for l in lines if l.strip().startswith(PAYLOAD_PREFIXES)]
    return "\n".join(kept)


def index(lines):
    """把快照切成 [(原始路径, [该节点的所有附属行])]。"""
    nodes = []
    cur = None
    for line in lines:
        if line.startswith("NODE "):
            m = NODE_RE.match(line)
            cur = (m.group(1) if m else "", [line])
            nodes.append(cur)
        elif cur is not None and line.startswith("  "):
            cur[1].append(line)
        elif line.startswith("END"):
            break
    return nodes


def build_map(nodes):
    """归一化路径 → [(原始路径, 附属行)]。同一归一化键可能有多个原始路径。"""
    out = {}
    for raw, lines in nodes:
        out.setdefault(norm_path(raw), []).append((raw, lines))
    return out


def car_body_present(nodes) -> bool:
    """整车是否存在。dump 里主场景根是 "."，其子节点路径形如 Vehicle/CarBody。"""
    for rel, _ in nodes:
        if rel == "%s/%s" % (VEHICLE_PREFIX, CAR_BODY_NAME):
            return True
    return False


def find_veh_lines(lines):
    """收集所有 VEH 状态行（它们是车辆节点的后续行，不是 NODE 行）。"""
    out = []
    for line in lines:
        m = VEH_RE.match(line)
        if m:
            out.append(tuple(float(m.group(i)) for i in range(1, 6)))
    return out


def _data_lines(lines):
    """节点的附属数据行（去掉 NODE 头）。用于「结构重排」时的指纹比对。"""
    return [l for l in lines[1:]]


def compare_scope(a_map, b_map, want_vehicle, args, label):
    """比对某一棵子树。

    返回 (ok, report_lines)。report_lines 是可直接打印的说明行。
    """
    a_keys = {k: v for k, v in a_map.items() if is_vehicle(k) == want_vehicle}
    b_keys = {k: v for k, v in b_map.items() if is_vehicle(k) == want_vehicle}

    common = [k for k in a_keys if k in b_keys]
    only_a = [k for k in a_keys if k not in b_keys]
    only_b = [k for k in b_keys if k not in a_keys]

    # 同键但内容不同（归一化后仍不同 → 真实差异）
    content_diff = []
    for k in common:
        la = a_keys[k][0][1]
        lb = b_keys[k][0][1]
        if la != lb:
            content_diff.append((k, la, lb))

    # ---- 「仅一侧存在」的节点：先按末段名配对 ----
    b_by_leaf = {}
    for k in only_b:
        b_by_leaf.setdefault(leaf(k), []).append(k)
    a_by_leaf = {}
    for k in only_a:
        a_by_leaf.setdefault(leaf(k), []).append(k)

    rearranged = []      # 结构重排（父层级变化，数据一致）
    empty_added = []     # 空容器节点新增
    empty_removed = []   # 空容器节点删除
    real_only_a = []     # 真实节点删除
    real_only_b = []     # 真实节点新增

    matched_b = set()
    matched_a = set()
    for k in sorted(only_a):
        la = a_keys[k][0][1]
        lk = leaf(k)
        cand = b_by_leaf.get(lk, [])
        hit = None
        for ck in cand:
            if ck in matched_b:
                continue
            lb = b_keys[ck][0][1]
            if _data_lines(la) == _data_lines(lb):
                hit = ck
                break
        if hit:
            rearranged.append((k, hit))
            matched_a.add(k)
            matched_b.add(hit)
        elif not payload_of(la):
            empty_removed.append(k)
            matched_a.add(k)
        else:
            real_only_a.append(k)
            matched_a.add(k)

    for k in sorted(only_b):
        if k in matched_b:
            continue
        lb = b_keys[k][0][1]
        if not payload_of(lb):
            empty_added.append(k)
        else:
            real_only_b.append(k)

    # 车辆子树里 pitch 抖动会传导到 global_transform，单独处理
    if scope_is_vehicle:
        content_diff = [(k, la, lb) for (k, la, lb) in content_diff
                        if not _only_veh_transform_diff(la, lb)]

    ok = not (content_diff or real_only_a or real_only_b)
    if args.strict_struct:
        ok = ok and not (rearranged or empty_added or empty_removed)

    lines = []
    lines.append("节点数 A=%d B=%d | 仅 A 有=%d | 仅 B 有=%d | 内容不同=%d"
                 % (len(a_keys), len(b_keys),
                    len(only_a), len(only_b), len(content_diff)))
    if rearranged:
        lines.append("   [结构重排] 父层级变化、数据一致 → 不判失败（%d 对）:" % len(rearranged))
        for k, hit in rearranged[:args.max_report]:
            lines.append("      %s  ≡  %s" % (k, hit))
        if len(rearranged) > args.max_report:
            lines.append("      …… 还有 %d 对未显示" % (len(rearranged) - args.max_report))
    if empty_added or empty_removed:
        lines.append("   [空容器节点增删] 无 MESH/材质/相机/光源载荷 → 不判失败（+%d / -%d）:"
                     % (len(empty_added), len(empty_removed)))
        for k in (empty_added + empty_removed)[:args.max_report]:
            lines.append("      %s" % k)
    if real_only_a:
        lines.append("   [真实节点删除] %d 个:" % len(real_only_a))
        for k in real_only_a[:args.max_report]:
            lines.append("      %s" % k)
    if real_only_b:
        lines.append("   [真实节点新增] %d 个:" % len(real_only_b))
        for k in real_only_b[:args.max_report]:
            lines.append("      %s" % k)
    if content_diff:
        lines.append("   [内容不同] %d 个:" % len(content_diff))
        shown = 0
        for k, la, lb in content_diff:
            if shown >= args.max_report:
                break
            lines.append("      %s" % k)
            if args.verbose:
                for x, y in zip(la, lb):
                    if x != y:
                        lines.append("         A: %s" % x.strip()[:200])
                        lines.append("         B: %s" % y.strip()[:200])
            shown += 1
    return ok, lines


def _only_veh_transform_diff(la, lb):
    """车辆子树里，是否只是 XFORM 行不同（pitch 抖动传导）而非真实差异。"""
    a_m = [l for l in la if l.strip().startswith("XFORM")]
    b_m = [l for l in lb if l.strip().startswith("XFORM")]
    if len(a_m) != 1 or len(b_m) != 1:
        return False
    if a_m[0] == b_m[0]:
        return False
    a_rest = [l for l in la if not l.strip().startswith("XFORM")]
    b_rest = [l for l in lb if not l.strip().startswith("XFORM")]
    return a_rest == b_rest


def main() -> int:
    ap = argparse.ArgumentParser(
        description="比对场景树状态快照，判定重构是否改变世界生成结果")
    ap.add_argument("dump_a", type=Path, help="快照 A（如 OLD 版本的 dump）")
    ap.add_argument("dump_b", type=Path, help="快照 B（如 NEW 版本的 dump）")
    ap.add_argument("--pitch-tol", type=float, default=1e-6,
                    help="pitch 允许的绝对偏差（弧度），默认 1e-6")
    ap.add_argument("--strict-struct", action="store_true",
                    help="结构重排 / 空容器节点增删也算失败（默认不算）")
    ap.add_argument("--verbose", action="store_true", help="打印每个差异节点的明细")
    ap.add_argument("--max-report", type=int, default=20, help="最多打印 N 条差异明细")
    args = ap.parse_args()

    a_lines = args.dump_a.read_text(encoding="utf-8", errors="replace").splitlines()
    b_lines = args.dump_b.read_text(encoding="utf-8", errors="replace").splitlines()

    a_nodes = index(a_lines)
    b_nodes = index(b_lines)
    a_map = build_map(a_nodes)
    b_map = build_map(b_nodes)

    # ---- 整车存在性检查（防「全绿假象」）----
    a_car = car_body_present(a_nodes)
    b_car = car_body_present(b_nodes)
    if not a_car or not b_car:
        print("[FAIL] 整车未生成（%s 缺少 %s/%s）" % (
            args.dump_a.name if not a_car else args.dump_b.name,
            VEHICLE_PREFIX, CAR_BODY_NAME))
        print("       这会让像素比对给出「两次完全一致」的假绿灯，必须先修编译错误。")
        return 1

    # ---- 非车辆子树 ----
    print("=== 非车辆子树（世界 / 道路 / 地形 / 景观 / 材质 / 网格）===")
    ok_world, world_lines = compare_scope(a_map, b_map, is_vehicle, args, "world")
    for l in world_lines:
        print(l)
    if ok_world:
        print("[PASS] 非车辆子树一致（归一化后）—— 生成层确定性达标。")
    else:
        print("[FAIL] 非车辆子树存在真实差异 —— 这属于真实的行为漂移，必须解释。")

    # ---- 车辆子树：pitch 容差 ----
    a_veh = find_veh_lines([l for _, ls in a_nodes for l in ls])
    b_veh = find_veh_lines([l for _, ls in b_nodes for l in ls])
    print()
    print("=== 车辆子树（pitch 用容差判定）===")
    if not a_veh or not b_veh:
        print("[FAIL] 没读到车辆状态行")
        return 1
    max_d = 0.0
    for va, vb in zip(a_veh, b_veh):
        for idx, label in enumerate(("pitch", "yaw", "speed", "dist", "steer")):
            d = abs(va[idx] - vb[idx])
            if idx == 0:
                max_d = max(max_d, d)
            elif d > 1e-9:
                print("   %s 偏差 %g（超出预期，请检查是否有第二个不确定源）" % (label, d))
    print("Δpitch = %.3e rad（容差 %.0e）" % (max_d, args.pitch_tol))
    ok_pitch = max_d <= args.pitch_tol
    if ok_pitch:
        print("[PASS] pitch 偏差在容差内。")
    else:
        print("[FAIL] pitch 偏差超出容差。")

    # ---- 车辆子树其他内容 ----
    ok_veh, veh_lines = compare_scope(a_map, b_map, is_vehicle, args, "vehicle")
    for l in veh_lines:
        print(l)
    if not ok_veh:
        print("   注意：车辆子树的差异若是 XFORM（global_transform）不同，")
        print("        来自 pitch 抖动传导；若还有别的差异，请查是不是有第二个不确定源。")

    print()
    verdict = ok_world and ok_pitch and ok_veh
    print("=== 判定: %s ===" % ("PASS" if verdict else "FAIL"))
    if not verdict:
        reasons = []
        if not ok_world:
            reasons.append("非车辆子树漂移")
        if not ok_pitch:
            reasons.append("pitch 超容差")
        if not ok_veh:
            reasons.append("车辆子树漂移")
        print("失败原因: %s" % " ".join(reasons))
    return 0 if verdict else 1


if __name__ == "__main__":
    sys.exit(main())
