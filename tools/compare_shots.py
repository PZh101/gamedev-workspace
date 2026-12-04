#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""对比两组截图的逐像素差异（纯 PIL，无 numpy 依赖）。

用法：
    python tools/compare_shots.py <目录A> <目录B> [文件名前缀 ...]
"""
import os
import sys
from pathlib import Path

from PIL import Image, ImageChops


def mean_abs_diff(a: Image.Image, b: Image.Image) -> float:
    """两图逐像素平均绝对差（0~255）。"""
    diff = ImageChops.difference(a, b).convert("L")
    hist = diff.histogram()
    total = sum(hist)
    if total == 0:
        return 0.0
    return sum(i * c for i, c in enumerate(hist)) / total


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    a_dir = Path(sys.argv[1])
    b_dir = Path(sys.argv[2])
    names = sys.argv[3:] or sorted(p.name for p in a_dir.glob("*.png"))

    worst = 0.0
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
        m = mean_abs_diff(ia, ib)
        bbox = ImageChops.difference(ia, ib).getbbox()
        worst = max(worst, m)
        flag = "OK  " if m == 0.0 else "DIFF"
        print(f"[{flag}] {name}: 平均像素差 {m:.4f}  差异区域={bbox}")

    print(f"最大平均像素差 = {worst:.4f}")
    return 0 if worst == 0.0 else 1


if __name__ == "__main__":
    sys.exit(main())
