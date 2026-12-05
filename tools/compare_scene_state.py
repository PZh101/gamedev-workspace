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
两者都会让「路径字符串」变掉，但**都不是行为漂移**。本工具做两级归一化：

  1. **实例号归一化**：路径里的 `@154` → `@#`
     （例：`RoadSystem/RoadSigns/@Node3D@154` ≡ `.../@Node3D@155`）
     同一归一化路径下的多个节点按**内容多重集**比较，数量变化也算差异。
  2. **末段名等价匹配**：归一化后仍只在一侧存在的路径，按**末段节点名**配对。
     配对成功且数据完全一致 → 判为「结构重排（父层级变化）」，
     属于组件化的必然结果，**不判 FAIL**；
     同名但**数据不一致**（两侧都有 MESH/材质/相机/光源载荷）→ 判为
     「同名节点内容不同」（**数据变了**，不是结构变了），**判 FAIL**；
     配对不上、或一侧根本没有载荷 → 判为「真实节点增删」，**判 FAIL**。

  · 纯容器路径（其下没有任何 MESH/MMESH/CAM/LIGHT/SUBVP 数据）单独增删
    → 判为「空容器增删」，**不判 FAIL**（它不产生任何可见效果）。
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

版本与措辞
----------
同一份差异，用**不同版本的比对器**可能报出不同措辞，但**判定结论一致**：
  · `c55853a` 之前：末段名配对失败即落入「真实节点增删」；
  · `949f21f` 之后：报「[内容不同]」或「[同名节点内容不同]」。
两者**都是 FAIL**。所以引用本工具的输出写文档时，
**要连比对器的 commit 一起写，或者直接写结论、不写原始措辞**，
否则以后看的人会以为结论变了。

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
# 可见载荷行：有这些行才算「有渲染效果」
PAYLOAD_PREFIXES = ("MESH", "MMESH", "CAM", "LIGHT", "SUBVP")


def norm_path(path: str) -> str:
    """实例号归一化：@Node3D@154 → @Node3D@#。"""
    return INST_RE.sub("@#", path)


def leaf(path: str) -> str:
    """末段节点名（归一化后），用于「父层级变了」的等价匹配。"""
    return path.rsplit("/", 1)[-1]


def is_vehicle(path: str) -> bool:
    return path == VEHICLE_PREFIX or path.startswith(VEHICLE_PREFIX + "/")


def data_lines(lines):
    """节点的附属数据行（去掉 NODE 头）。"""
    return list(lines[1:])


def has_payload(record) -> bool:
    """这条记录里有没有可见载荷（MESH/MMESH/CAM/LIGHT/SUBVP）。"""
    return any(l.strip().startswith(PAYLOAD_PREFIXES) for l in record)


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
    """归一化路径 → 该路径下所有原始节点的记录（内容排序的多重集）。

    同一个归一化路径可能对应多个原始路径（Godot 的 @Node3D@154 / @155 …），
    它们必须按**内容多重集**整体比较：数量变了也要看出来。
    """
    out = {}
    raws = {}
    for raw, lines in nodes:
        key = norm_path(raw)
        out.setdefault(key, []).append(data_lines(lines))
        raws.setdefault(key, []).append(raw)
    for key in out:
        out[key].sort(key=lambda rec: "\n".join(rec))
        raws[key].sort()
    return out, raws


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


def _only_transform_diff(a_records, b_records) -> bool:
    """差异是否只是 global_transform / 车辆状态行（pitch 抖动传导），而非真实内容变化。

    车辆子树里 pitch 一变，VEH 状态行与各部件的 XFORM 会同时变 —— 这两者由
    「pitch 容差」这一条单独判定，不应再在「内容不同」里重复计一次。
    """
    if len(a_records) != len(b_records):
        return False

    def strip(rec):
        return tuple(l for l in rec
                     if not l.strip().startswith("XFORM")
                     and not l.strip().startswith("VEH "))

    return sorted(strip(rec) for rec in a_records) == \
           sorted(strip(rec) for rec in b_records)


def compare_scope(a_map, b_map, want_vehicle, args, label, a_raw=None, b_raw=None):
    """比对某一棵子树。返回 (ok, report_lines)。"""
    a_keys = {k for k in a_map if is_vehicle(k) == want_vehicle}
    b_keys = {k for k in b_map if is_vehicle(k) == want_vehicle}
    a_node_cnt = sum(len(a_raw[k]) for k in a_keys) if a_raw else len(a_keys)
    b_node_cnt = sum(len(b_raw[k]) for k in b_keys) if b_raw else len(b_keys)

    common = sorted(a_keys & b_keys)
    only_a = sorted(a_keys - b_keys)
    only_b = sorted(b_keys - a_keys)

    content_diff = []
    for k in common:
        if a_map[k] != b_map[k]:
            content_diff.append(k)

    # ---- 「仅一侧存在」的路径：先按末段名配对（结构重排）----
    a_leaf = {}
    for k in only_a:
        a_leaf.setdefault(leaf(k), []).append(k)
    b_leaf = {}
    for k in only_b:
        b_leaf.setdefault(leaf(k), []).append(k)
    used_b = set()
    used_a = set()
    rearranged = []
    same_leaf_changed = []   # 同名节点但数据不同 → 数据变了，不是结构变了
    empty_added = []
    empty_removed = []
    real_only_a = []
    real_only_b = []

    def has_payload_at(m, k):
        return any(has_payload(rec) for rec in m[k])

    for k in only_a:
        cands = [ck for ck in b_leaf.get(leaf(k), []) if ck not in used_b]
        hit = None
        for ck in cands:
            if a_map[k] == b_map[ck]:
                hit = ck
                break
        if hit:
            rearranged.append((k, hit))
            used_b.add(hit)
            used_a.add(k)
            continue
        # 同末段名、双方都有载荷、但数据不一致 → 这是「数据变了」，
        # 不是「结构变了」。不配对的话会被误报成「节点删除 + 节点新增」。
        diff_hit = None
        for ck in cands:
            if has_payload_at(a_map, k) and has_payload_at(b_map, ck):
                diff_hit = ck
                break
        if diff_hit:
            same_leaf_changed.append((k, diff_hit))
            used_b.add(diff_hit)
            used_a.add(k)
            continue
        if not has_payload_at(a_map, k):
            empty_removed.append(k)
        else:
            real_only_a.append(k)
        used_a.add(k)

    for k in only_b:
        if k in used_b:
            continue
        # 反向：找一个同末段名、双方都有载荷、且未配对的 A 侧节点
        diff_hit = None
        for ck in a_leaf.get(leaf(k), []):
            if ck in used_a:
                continue
            if has_payload_at(a_map, ck) and has_payload_at(b_map, k):
                diff_hit = ck
                break
        if diff_hit:
            same_leaf_changed.append((diff_hit, k))
            used_a.add(diff_hit)
            used_b.add(k)
            continue
        if not has_payload_at(b_map, k):
            empty_added.append(k)
        else:
            real_only_b.append(k)

    # 车辆子树里 pitch 抖动会传导到 global_transform，单独处理
    if want_vehicle:
        content_diff = [k for k in content_diff
                        if not _only_transform_diff(a_map[k], b_map[k])]

    ok = not (content_diff or real_only_a or real_only_b or same_leaf_changed)
    if args.strict_struct:
        ok = ok and not (rearranged or empty_added or empty_removed)

    lines = []
    if not a_keys and not b_keys:
        # 自检：两棵子树都空 → 说明作用域筛选出了问题（例如把函数当成布尔传入），
        # 这种情况下「零差异」是假绿灯，必须硬失败而不是 PASS。
        lines.append("   [内部错误] 本子树在两份快照里都没有节点（节点数 0）—— "
                     "判定逻辑有误，不能据此判 PASS。")
        return False, lines
    lines.append("节点数 A=%d B=%d（原始节点 A=%d B=%d）| 仅 A 有=%d | 仅 B 有=%d | 内容不同=%d"
                 % (len(a_keys), len(b_keys), a_node_cnt, b_node_cnt,
                    len(only_a), len(only_b), len(content_diff)))
    if rearranged:
        lines.append("   [结构重排] 父层级变化、数据一致 → 不判失败（%d 组）:" % len(rearranged))
        for k, hit in rearranged[:args.max_report]:
            lines.append("      %s  ≡  %s" % (k, hit))
        if len(rearranged) > args.max_report:
            lines.append("      …… 还有 %d 组未显示" % (len(rearranged) - args.max_report))
    if same_leaf_changed:
        lines.append("   [同名节点内容不同] 同末段名、两侧都有载荷，但数据不一致"
                     " → 数据变了（判失败，%d 组）:" % len(same_leaf_changed))
        for k, hit in same_leaf_changed[:args.max_report]:
            lines.append("      %s  ≠  %s" % (k, hit))
        if len(same_leaf_changed) > args.max_report:
            lines.append("      …… 还有 %d 组未显示" % (len(same_leaf_changed) - args.max_report))
    if empty_added or empty_removed:
        lines.append("   [空容器增删] 无 MESH/材质/相机/光源载荷 → 不判失败（+%d / -%d）:"
                     % (len(empty_added), len(empty_removed)))
        for k in (empty_added + empty_removed)[:args.max_report]:
            lines.append("      %s" % k)
    if real_only_a:
        lines.append("   [真实节点删除] %d 组:" % len(real_only_a))
        for k in real_only_a[:args.max_report]:
            lines.append("      %s" % k)
    if real_only_b:
        lines.append("   [真实节点新增] %d 组:" % len(real_only_b))
        for k in real_only_b[:args.max_report]:
            lines.append("      %s" % k)
    if content_diff:
        lines.append("   [内容不同] %d 组:" % len(content_diff))
        for k in content_diff[:args.max_report]:
            lines.append("      %s" % k)
            if args.verbose:
                for ra, rb in zip(a_map[k], b_map[k]):
                    for x, y in zip(ra, rb):
                        if x != y:
                            lines.append("         A: %s" % x.strip()[:200])
                            lines.append("         B: %s" % y.strip()[:200])
    return ok, lines


def main() -> int:
    ap = argparse.ArgumentParser(
        description="比对场景树状态快照，判定重构是否改变世界生成结果")
    ap.add_argument("dump_a", type=Path, help="快照 A（如 OLD 版本的 dump）")
    ap.add_argument("dump_b", type=Path, help="快照 B（如 NEW 版本的 dump）")
    ap.add_argument("--pitch-tol", type=float, default=1e-6,
                    help="pitch 允许的绝对偏差（弧度），默认 1e-6")
    ap.add_argument("--strict-struct", action="store_true",
                    help="结构重排 / 空容器增删也算失败（默认不算）")
    ap.add_argument("--verbose", action="store_true", help="打印每个差异节点的明细")
    ap.add_argument("--max-report", type=int, default=20, help="最多打印 N 条差异明细")
    args = ap.parse_args()
    a_lines = args.dump_a.read_text(encoding="utf-8", errors="replace").splitlines()
    b_lines = args.dump_b.read_text(encoding="utf-8", errors="replace").splitlines()

    a_nodes = index(a_lines)
    b_nodes = index(b_lines)
    a_map, a_raw = build_map(a_nodes)
    b_map, b_raw = build_map(b_nodes)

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
    ok_world, world_lines = compare_scope(a_map, b_map, False, args, "world",
                                          a_raw, b_raw)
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
    ok_veh, veh_lines = compare_scope(a_map, b_map, True, args, "vehicle",
                                       a_raw, b_raw)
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
