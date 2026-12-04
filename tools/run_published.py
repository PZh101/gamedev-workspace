#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""在**私有沙箱**里运行已发布的产物并收集截图——不碰 build/_shots/。

为什么需要这个：
  产物 exe+pck 放在 build/ 里，而 build/_shots/ 是所有截图的默认落点
  （res://_shots 在导出产物里会 globalize 到 exe 所在目录）。
  如果直接在 build/ 里跑 exe，截图会写进 build/_shots/，与队友的验收
  互相覆盖——general-purpose-3 就因为这个被误杀过一次：
  他的 verify_cockpit.py 刚产出 5 张 auto_*.png，被另一方的
  rmtree(build/_shots) 清掉，只剩 3 张 → 报"导出产物只产出 3 张驾驶截图"。

  这里的做法：把 exe+pck 复制到一个 mkdtemp 私有目录再跑，
  截图落在私有目录里，跑完清理。与任何并发操作完全隔离。

用法：
    python tools/run_published.py                     # 跑 auto-drive + exterior-shot
    python tools/run_published.py --mode exterior     # 只跑 exterior-shot
    python tools/run_published.py --keep              # 保留沙箱目录（便于查看截图）
    python tools/run_published.py --out /tmp/shots    # 把截图拷到指定目录
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

WS = r"D:/code/zhp/AI-Project/游戏开发/gamedev-workspace"
BUILD = os.path.join(WS, "build")
EXE_NAME = "HighwayDrive.exe"
ERR_RE = re.compile(r"SCRIPT ERROR|Parse Error|Failed to load script|Invalid call|Invalid get index", re.I)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", default="both", choices=["both", "drive", "exterior"])
    ap.add_argument("--keep", action="store_true", help="保留沙箱目录")
    ap.add_argument("--out", default="", help="把截图拷到指定目录")
    ap.add_argument("--fixed-fps", type=int, default=60)
    args = ap.parse_args()

    src = os.path.join(BUILD, EXE_NAME)
    pck = os.path.join(BUILD, "HighwayDrive.pck")
    for p in (src, pck):
        if not os.path.exists(p):
            print("缺少产物: %s" % p, file=sys.stderr)
            return 2

    sandbox = tempfile.mkdtemp(prefix="hd_published_")
    shutil.copy2(src, os.path.join(sandbox, EXE_NAME))
    shutil.copy2(pck, os.path.join(sandbox, "HighwayDrive.pck"))
    print("私有沙箱: %s" % sandbox)

    modes = []
    if args.mode in ("both", "drive"):
        modes.append(("--auto-start", "0", "--auto-drive"))
    if args.mode in ("both", "exterior"):
        modes.append(("--auto-start", "0", "--exterior-shot"))

    rc_all = 0
    for user_args in modes:
        shots = os.path.join(sandbox, "_shots")
        shutil.rmtree(shots, ignore_errors=True)
        cmd = [os.path.join(sandbox, EXE_NAME)]
        if args.fixed_fps > 0:
            cmd += ["--fixed-fps", str(args.fixed_fps)]
        cmd += ["--"] + list(user_args)
        print("\n$ " + " ".join(cmd))
        proc = subprocess.run(cmd, cwd=sandbox, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=300)
        out = proc.stdout.decode("utf-8", "replace")
        errs = [ln for ln in out.splitlines() if ERR_RE.search(ln)]
        n = len([f for f in os.listdir(shots)]) if os.path.isdir(shots) else 0
        print("  exit=%d  errlines=%d  截图数=%d" % (proc.returncode, len(errs), n))
        for ln in errs[:5]:
            print("  !! " + ln.strip())
        if proc.returncode != 0 or errs:
            rc_all = 1
        for f in sorted(os.listdir(shots)) if os.path.isdir(shots) else []:
            print("    " + f)

    if args.out:
        os.makedirs(args.out, exist_ok=True)
        shots = os.path.join(sandbox, "_shots")
        if os.path.isdir(shots):
            for f in os.listdir(shots):
                shutil.copy2(os.path.join(shots, f), os.path.join(args.out, f))
            print("\n截图已拷贝到 %s" % args.out)

    if args.keep:
        print("\n沙箱保留: %s" % sandbox)
    else:
        shutil.rmtree(sandbox, ignore_errors=True)
        print("\n沙箱已清理（build/_shots/ 未被触碰）")

    return rc_all


if __name__ == "__main__":
    sys.exit(main())
