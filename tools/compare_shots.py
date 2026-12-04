#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""对比两组截图的逐像素差异（纯 PIL，无 numpy 依赖）。

用法：
    python tools/compare_shots.py <目录A> <目录B> [文件名前缀 ...]

防「全绿假象」
-------------
只看「平均像素差」有一个致命漏洞：**如果整车根本没生成**（scripts/car/ 被误删、
上游解析错误导致 CarPart 类加载失败……），两次跑出来的都是「只有路面和草地」
的空场景 → 平均像素差 = 0.0000 → 退出码 0，看起来像「完美的确定性」。

所以本工具在比对前**先证明画面里真的有车**：
  · 用与 tools/verify_cockpit.py 的 verify_exterior() **完全相同的算法与阈值**
    （车漆像素占比 < 2% → 判定整车未渲染出来）；
  · 车漆判据只适用于车外环绕图（文件名前缀 ext_），
    用 --car-check all 可以对所有图强制执行，用 --car-check off 可以关闭。

选项：
    --car-check {auto,all,off}
        auto（默认）= 只对 ext_* 车外环绕图做整车存在性检查；
        all = 对所有图都做；off = 不做（不推荐）。
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageChops

# 与 tools/verify_cockpit.py 的 verify_exterior() 保持一致
PAINT_MIN_R, PAINT_MAX_R = 70, 210
PAINT_MAX_GB = 90
PAINT_MIN_RG = 40
PAINT_RATIO_MIN = 0.02
SAMPLE_STEP = 3


def mean_abs_diff(a: Image.Image, b: Image.Image) -> float:
    """两图逐像素平均绝对差（0~255）。"""
    diff = ImageChops.difference(a, b).convert("L")
    hist = diff.histogram()
    total = sum(hist)
    if total == 0:
        return 0.0
    return sum(i * c for i, c in enumerate(hist)) / total


def paint_ratio(img: Image.Image) -> float:
    """红色车身漆像素占比（判据与 verify_cockpit.verify_exterior 一致）。"""
    w, h = img.size
    px = img.load()
    paint = 0
    total = 0
    for y in range(0, h, SAMPLE_STEP):
        for x in range(0, w, SAMPLE_STEP):
            total += 1
            r, g, b = px[x, y]
            if (PAINT_MIN_R <= r <= PAINT_MAX_R and g < PAINT_MAX_GB
                    and b < PAINT_MAX_GB and r - g > PAINT_MIN_RG):
                paint += 1
    return paint / max(total, 1)


def main() -> int:
    ap = argparse.ArgumentParser(description="对比两组截图的逐像素差异")
    ap.add_argument("dir_a", type=Path)
    ap.add_argument("dir_b", type=Path)
    ap.add_argument("names", nargs="*", help="要对比的文件名（默认取目录A下全部 png）")
    ap.add_argument("--car-check", choices=("auto", "all", "off"), default="auto",
                    help="整车存在性检查范围，默认 auto（只查 ext_*）")
    args = ap.parse_args()

    a_dir, b_dir = args.dir_a, args.dir_b
    names = args.names or sorted(p.name for p in a_dir.glob("*.png"))

    worst = 0.0
    missing_car = []
    for name in names:
        pa, pb = a_dir / name, b_dir / name
        if not pa.exists() or not pb.exists():
            print(f"[SKIP] {name}: 文件缺失")
            continue
        ia = Image.open(pa).convert("RGB")
        ib = Image.open(pb).convert("RGB")
        if ia.size != ib.size:
            print(f"[FAIL] {name}: 尺寸不同 {ia.size} vs {ib.size}")
            worst = 999.0
            continue

        # ---- 整车存在性检查（防「两次完全一致」的假绿灯）----
        do_check = (args.car_check == "all"
                    or (args.car_check == "auto" and name.startswith("ext_")))
        if do_check:
            for tag, img in (("A", ia), ("B", ib)):
                ratio = paint_ratio(img)
                if ratio < PAINT_RATIO_MIN:
                    missing_car.append((name, tag, ratio))
                    print(f"[FAIL] {name}({tag}): 车漆像素仅 {ratio:.1%}，"
                          f"整车可能没渲染出来 —— 这一对不能算「确定性通过」")

        m = mean_abs_diff(ia, ib)
        bbox = ImageChops.difference(ia, ib).getbbox()
        worst = max(worst, m)
        flag = "OK  " if m == 0.0 else "DIFF"
        print(f"[{flag}] {name}: 平均像素差 {m:.4f}  差异区域={bbox}")

    print(f"最大平均像素差 = {worst:.4f}")
    if missing_car:
        print(f"[FAIL] 有 {len(missing_car)} 张图缺少整车 —— "
              f"「两次完全一致」是假绿灯（先修编译错误 / 确认 scripts/car/ 未被误删）")
        return 1
    return 0 if worst == 0.0 else 1


if __name__ == "__main__":
    sys.exit(main())
