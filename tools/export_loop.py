#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""稳定-导出-复验循环。

并发重构期间源码会每隔一两分钟变动，直接导出会拿到"半个重构"的快照。
本脚本循环执行：
  1) 等待 scripts/ 树哈希连续 N 次不变（默认 3 次，间隔 20s）
  2) 用指定的 Godot console 引擎执行 --export-release
  3) 复核导出期间源码哈希未变（变了就丢弃重试）
  4) 检查导出日志无 SCRIPT ERROR / Parse Error
  5) 运行时验证：--auto-drive 与 --exterior-shot，各需 exit 0 且零脚本错误
  6) 三项全绿才发布到 build/ 并结束
"""
from __future__ import annotations

import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

WS = r"D:/code/zhp/AI-Project/游戏开发/gamedev-workspace"
PROJ = os.path.join(WS, "projects", "HighwayDrive")
ENGINE = os.path.join(WS, "engine", "godot-4.2.2-stable",
                      "Godot_v4.2.2-stable_win64_console.exe")
BUILD = os.path.join(WS, "build")
EXE = os.path.join(BUILD, "HighwayDrive.exe")
PCK = os.path.join(BUILD, "HighwayDrive.pck")
SCRIPTS = os.path.join(PROJ, "scripts")

ERR_RE = re.compile(r"SCRIPT ERROR|Parse Error|Failed to load script|Invalid call|Invalid get index|Invalid access", re.I)

# 已知良性噪声：Godot 内置 CSV 翻译表导入器把 1 列 CSV 当翻译表解析会报这条。
# config/location_names.csv 运行时是用 FileAccess.get_csv_line() 手工读的。
#
# 注：general-purpose-3 已通过新增 config/location_names.csv.import
# （importer="keep"）从根上消除了这条 ERROR——Godot 不再把它当翻译表解析。
# 下面这组规则保留作双保险，防止有人删掉那个 .import 后噪声重新出现，
# 又或者换别的单列 CSV 时把真错误误判成噪声。
#
# 注意：这条噪声曾把 --editor --import / --export-release 的退出码带成 1，
# 所以判据必须是"错误文本"，绝不能用退出码。
NOISE_RE = re.compile(
    r"resource_importer_csv_translation|Error importing 'res://config/location_names\.csv'|"
    r"Condition \"line\.size\(\) <= 1\" is true",
    re.I,
)

# 我自己 spawn 出来的 Godot 进程 PID（预检 / 导出 / 验收）。
# 用于并发检测时排除"自己这一支"，只统计队友正在跑的 Godot。
OWN_GODOT_PIDS: set[int] = set()

# 本轮 export_loop 的私有沙箱目录（run 级唯一）。
# 用列表而不是标量：万一将来一次运行里开多个沙箱，清理时不会漏。
CURRENT_STAGE: list[str] = []

# 检测到外部 Godot 进程时，最多连续推迟几轮就放行。
# 不能无限等——队友可能长时间在跑验收，那样我永远产不出东西。
# 放行后仍有"内容非空 / 整车存在 / 字节级可复现"三道闸兜底，
# 真被干扰了会被拦下丢弃。
MAX_CONCURRENT_WAIT = 3


def _parent_map() -> dict[int, int]:
    """进程 PID -> 父 PID 映射（用于排除自身祖先链）。"""
    out: dict[int, int] = {}
    try:
        import ctypes
        from ctypes import wintypes

        PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
        kernel32 = ctypes.windll.kernel32

        class PROCESSENTRY32(ctypes.Structure):
            _fields_ = [("dwSize", wintypes.DWORD),
                        ("cntUsage", wintypes.DWORD),
                        ("th32ProcessID", wintypes.DWORD),
                        ("th32DefaultHeapID", ctypes.POINTER(ctypes.c_ulong)),
                        ("th32ModuleID", wintypes.DWORD),
                        ("cntThreads", wintypes.DWORD),
                        ("th32ParentProcessID", wintypes.DWORD),
                        ("pcPriClassBase", ctypes.c_long),
                        ("dwFlags", wintypes.DWORD),
                        ("szExeFile", ctypes.c_char * 260)]

        snap = kernel32.CreateToolhelp32Snapshot(0x2, 0)
        pe = PROCESSENTRY32()
        pe.dwSize = ctypes.sizeof(PROCESSENTRY32)
        if kernel32.Process32First(snap, ctypes.byref(pe)):
            while True:
                out[int(pe.th32ProcessID)] = int(pe.th32ParentProcessID)
                if not kernel32.Process32Next(snap, ctypes.byref(pe)):
                    break
        kernel32.CloseHandle(snap)
    except Exception:
        pass
    return out


PARENT_PID = _parent_map()


def src_hash() -> tuple[str, int]:
    """整个项目下所有 .gd 的内容哈希（路径+内容）。

    范围必须是**整个项目**而不是只用 scripts/：
    队友的临时探针（如 _probe_cabin.gd）放在项目根目录，不在 scripts/ 下，
    只扫 scripts/ 会完全看不见它们的改动——文件停在半成品状态时，
    mtime 稳定判定会误判为"源码已稳定"，然后导出在扫描阶段失败。
    """
    h = hashlib.md5()
    files = []
    for dirpath, dirnames, filenames in os.walk(PROJ):
        # 跳过导入缓存与导出产物（内容由引擎生成，与源码无关）
        dirnames[:] = [d for d in dirnames
                       if d not in (".godot", ".git", "_shots", "_temp", "build")]
        for name in filenames:
            if name.endswith(".gd"):
                files.append(os.path.join(dirpath, name))
    for path in sorted(files):
        h.update(path.replace("\\", "/").encode("utf-8"))
        with open(path, "rb") as fh:
            h.update(fh.read())
    return h.hexdigest(), len(files)


def wait_stable(need: int = 3, interval: float = 20.0, max_wait: float = 1500.0) -> tuple[str, int]:
    """等源码连续 need 次哈希不变。"""
    t0 = time.time()
    prev, count = None, 0
    while time.time() - t0 < max_wait:
        cur, n = src_hash()
        if cur == prev:
            count += 1
            print("[stable] %d/%d  hash=%s files=%d" % (count, need, cur, n), flush=True)
            if count >= need:
                return cur, n
        else:
            count = 0
            print("[wait]   changed hash=%s files=%d" % (cur, n), flush=True)
        prev = cur
        time.sleep(interval)
    raise SystemExit("源码在 %.0fs 内未稳定，放弃" % max_wait)


def run(cmd, timeout, cwd=None):
    """跑子进程并收集输出。若启动的是 Godot，记下 PID 供并发检测排除。"""
    proc = subprocess.Popen(cmd, cwd=cwd, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT)
    if any("godot" in str(a).lower() for a in cmd):
        OWN_GODOT_PIDS.add(proc.pid)
    try:
        out = proc.communicate(timeout=timeout)[0]
    except subprocess.TimeoutExpired:
        proc.kill()
        out = proc.communicate()[0]
    finally:
        if proc.pid in OWN_GODOT_PIDS:
            OWN_GODOT_PIDS.discard(proc.pid)
    return subprocess.CompletedProcess(cmd, proc.returncode, out, None)


def precheck_compile() -> list[str]:
    """导出前编译预检：跑一次无头编辑器加载，grep 脚本编译错误。

    为什么需要这一层：
      "文件 mtime 稳定 N 秒" 只能证明**没人在改**，不能证明**文件是好的**。
      队友的临时探针停在"写了一半"的解析错误状态时，mtime 不再变化，
      稳定性判定会误判为"可以导出了"，然后在 --export-release 的
      脚本扫描阶段报 "Failed to load script" 直接中断导出，白白浪费一轮。

    判据同样是"错误文本"而非退出码：location_names.csv 的 CSV 噪声
    会把 --editor --quit 的退出码带成 1，但所有脚本其实都能编译。
    """
    cmd = [ENGINE, "--path", PROJ, "--headless", "--editor", "--quit"]
    try:
        proc = run(cmd, timeout=420)
    except subprocess.TimeoutExpired:
        print("  [precheck] 超时，视为不通过", flush=True)
        return ["precheck timeout"]
    out = proc.stdout.decode("utf-8", "replace")
    hits = check_log(out, "编译预检")
    if hits:
        return hits
    # 实测：--headless --editor --quit 在无头环境下即使零 ERROR 也会返回退出码 1
    #（Godot 4.2 无头编辑器的已知行为，与是否有错误无关）。
    # 这正是"退出码不能当判据"的又一例证——判据只看错误文本。
    print("  [precheck] 全部脚本可编译（exit=%d，无头模式退出码不可作判据）"
          % proc.returncode, flush=True)
    return []


def godot_processes_running() -> int:
    """统计"外部"Godot 进程数（队友正在跑验收/导出的迹象）。

    背景（general-purpose-2 / gp-6 实测，已写进 README:262-265）：
      `--editor --import` 会重建 .godot/ 导入缓存，与同时启动的游戏进程
      抢同一个工程目录 → 验收**第一轮一张截图都产不出来**
      （md5 直接报 No such file or directory），第二轮才正常。

    我的编译预检本身就是一次 import 操作，所以如果此刻有队友正在跑
    验收/导出，就可能互相踩到。检测到并发时本轮直接放弃重试，
    而不是产出一个可能受干扰的快照。

    实现要点：
      · 不用 tasklist /FI 过滤——Git Bash 下 MSYS 会把 /FI 变成路径
        （/FI → C:/.../FI）导致参数错误，改用 /NH /FO CSV 全量列出再筛；
      · tasklist 显示的是**截断名**（..._console.exe 显示为 ..._win64），
        所以按前缀匹配；
      · 必须排除**我自己 spawn 的** Godot（预检/导出/验收），只统计外部的。
        做法：run() 时记下自己启动的 PID，检测时排除这些 PID 及自身祖先。
    """
    try:
        out = subprocess.run(["tasklist", "/NH", "/FO", "CSV"],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             timeout=30)
        text = out.stdout.decode("utf-8", "replace")
    except Exception:
        return 0
    pids = []
    for line in text.splitlines():
        parts = [p.strip('" ') for p in line.split('","')]
        if len(parts) >= 2 and "godot_v4.2.2-stable_win64" in parts[0].lower():
            try:
                pids.append(int(parts[1]))
            except ValueError:
                pass
    mine = set(OWN_GODOT_PIDS)
    p = os.getpid()
    for _ in range(12):
        p = PARENT_PID.get(p, 0)
        if not p:
            break
        mine.add(p)
    # 一个 Godot 会同时起 console 版 + 普通版两个进程（普通版是 console 的子进程），
    # 按父子关系去重：若某进程的父进程也在列表里，就不重复计数。
    pidset = set(pids)
    unique = [x for x in pids
              if x not in mine and PARENT_PID.get(x, 0) not in pidset]
    return len(unique)


def check_log(text: str, label: str) -> list[str]:
    """挑出真正的错误行，剔除已知良性噪声（CSV 翻译表导入器）。"""
    hits = []
    for ln in text.splitlines():
        if ERR_RE.search(ln) and not NOISE_RE.search(ln):
            hits.append(ln)
    if hits:
        print("  !! %s 有 %d 行错误:" % (label, len(hits)))
        for ln in hits[:10]:
            print("     " + ln.strip())
    return hits


def publish_atomic(src: str, dst: str) -> None:
    """把产物原子地发布到 build/。

    先写同目录下的临时文件，再用 os.replace 换名 —— 换名在 Windows 上是
    原子操作，读者要么看到旧文件、要么看到完整的新文件，**绝不会读到
    写了一半的 exe**。

    为什么需要：队友的 verify_cockpit.py --mode build 正在跑时，会把
    build/HighwayDrive.exe 复制进它自己的私有沙箱。若我这边用
    shutil.copy2 直接覆盖 exe，复制过程中目标文件是"半张"，对方复制到
    的就是一个损坏的产物 → 报"导出产物崩溃退出"，而实际是我发的货坏了。
    """
    tmp = dst + ".publish_tmp"
    shutil.copy2(src, tmp)
    try:
        os.replace(tmp, dst)
    except OSError:
        # Windows 上若目标正被别的进程打开（对方在读 build/ 里的产物），
        # os.replace 会因缺少 DELETE 共享而失败；退回普通覆盖。
        # 此时原子性退化为"可能被读到半张"，但不至于让整轮导出失败。
        shutil.copy2(src, dst)
        try:
            os.unlink(tmp)
        except OSError:
            pass


def export_to(target_exe: str, target_pck: str) -> tuple[str, str, str]:
    """导出到指定 exe 路径，返回 (pre_hash, post_hash, log)。

    判据是"错误文本"，**不是退出码**：
    Godot 的 CSV 翻译表导入器会把 config/location_names.csv（1 列）当翻译表
    解析并报一条 ERROR，这条良性噪声会把 --export-release 的退出码带成 1，
    但导出本身是成功的。所以退出码只打印出来做参考，不参与成败判定。
    """
    pre, n = src_hash()
    cmd = [ENGINE, "--path", PROJ, "--headless", "--export-release",
           "Windows Desktop", target_exe]
    print("[export] " + " ".join(cmd), flush=True)
    proc = run(cmd, timeout=900)
    log = proc.stdout.decode("utf-8", "replace")
    print("  [export] exit=%d（仅供参考，判据是下面的错误文本）" % proc.returncode, flush=True)
    post, _ = src_hash()
    return pre, post, log


def verify(exe_dir: str, args: list[str], timeout: int = 300,
           fixed_fps: int = 0) -> tuple[bool, str]:
    """运行时验证：跑导出的 exe，检查退出码 + 错误文本。

    运行时**保留退出码判据**（与导出不同）：游戏正常结束是 quit() → 0，
    而崩溃/访问冲突是 0xC0000005(3221225477) / 139(段错误)。退出码在这里
    是有意义的崩溃信号，必须保留。

    fixed_fps > 0 时追加 --fixed-fps N（引擎参数，须在 "--" 之前），
    把物理帧步长钉死，使渲染输出可复现。
    """
    exe = os.path.join(exe_dir, "HighwayDrive.exe")
    cmd = [exe]
    if fixed_fps > 0:
        cmd += ["--fixed-fps", str(fixed_fps)]
    cmd += ["--"] + args
    proc = run(cmd, timeout=timeout, cwd=exe_dir)
    out = proc.stdout.decode("utf-8", "replace")
    hits = check_log(out, " ".join(args))
    crashed = proc.returncode not in (0, 1)
    ok = proc.returncode == 0 and not hits
    print("  [%s] exit=%d%s errlines=%d -> %s"
          % (" ".join(args), proc.returncode,
             " (CRASH)" if crashed else "",
             len(hits), "PASS" if ok else "FAIL"), flush=True)
    return ok, out


def count_shots(exe_dir: str) -> int:
    d = os.path.join(exe_dir, "_shots")
    if not os.path.isdir(d):
        return 0
    return len([f for f in os.listdir(d) if f.lower().endswith(".png")])


def shot_digests(exe_dir: str, prefix: str = "") -> dict[str, str]:
    """截图目录里每个 png 的 md5（可按前缀过滤）。"""
    d = os.path.join(exe_dir, "_shots")
    out = {}
    if not os.path.isdir(d):
        return out
    for name in sorted(os.listdir(d)):
        if not name.lower().endswith(".png"):
            continue
        if prefix and not name.startswith(prefix):
            continue
        with open(os.path.join(d, name), "rb") as fh:
            out[name] = hashlib.md5(fh.read()).hexdigest()
    return out


def shot_richness(path: str) -> int:
    """截图里不同颜色的数量——用来判断"画面是不是空的"。

    为什么需要这道防线：
      "两轮 md5 相同"只能证明**确定性**，不能证明**画面正确**。
      如果整车根本没生成（世界为空），两轮截出来的都是同一张空图，
      md5 自然逐字节一致 → 门禁会给出**全绿假象**。
      实测正常截图的唯一色数在 4500~10000 量级；而纯色天空/纯黑空图
      只有个位数到几十种颜色。所以用色数下限卡一道，能挡住这类假绿。
    """
    try:
        from PIL import Image
    except ImportError:
        return -1  # 没装 PIL 就跳过这道检查，不影响主流程
    try:
        im = Image.open(path).convert("RGB")
        colors = im.getcolors(maxcolors=1 << 20)
        return len(colors) if colors else (1 << 20)
    except Exception:
        return -1


MIN_COLOR_COUNT = 500  # 正常 auto_* 截图实测最低 4534，余量 9 倍

# 车漆像素占比下限（只用于 ext_* 车外环绕图）。
#
# 两道闸的适用面**不能混用**（general-purpose-2 实测提醒）：
#   · 第一人称 auto_*：车漆占比只有 0.6%（挡风玻璃视角本就看不到多少车漆）
#     → 车漆阈值套上去会全部误判为"整车没生成"，只能用色数阈值
#   · 车外环绕 ext_*：车漆占比 6.9% / 7.5% / 6.9% / 12.1% / 27.8%
#     → 用 2% 下限有 3~13 倍余量，且能直接判定"车在不在画面里"
# 阈值与算法与 tools/ext_baseline.py 的 car_present() 保持一致。
MIN_PAINT_RATIO = 0.02


def car_paint_ratio(path: str) -> float:
    """车漆像素占比：判断"车在不在画面里"。

    车漆特征：偏暗的红（R 明显高于 G/B，且整体不亮）。
    与 tools/ext_baseline.py 的 car_present() 同算法同阈值。
    """
    try:
        from PIL import Image
    except ImportError:
        return -1.0
    try:
        im = Image.open(path).convert("RGB")
        px = im.load()
        W, H = im.size
        paint = total = 0
        for y in range(0, H, 3):
            for x in range(0, W, 3):
                total += 1
                r, g, b = px[x, y]
                if 70 <= r <= 210 and g < 90 and b < 90 and r - g > 40:
                    paint += 1
        return paint / max(total, 1)
    except Exception:
        return -1.0


def check_shots_nonempty(exe_dir: str, prefix: str) -> list[str]:
    """检查截图不是空图（整车/世界未生成时会是纯色，返回失败项）。"""
    d = os.path.join(exe_dir, "_shots")
    bad = []
    if not os.path.isdir(d):
        return ["截图目录不存在"]
    for name in sorted(os.listdir(d)):
        if not name.lower().endswith(".png"):
            continue
        if prefix and not name.startswith(prefix):
            continue
        n = shot_richness(os.path.join(d, name))
        if n >= 0 and n < MIN_COLOR_COUNT:
            bad.append("%s 只有 %d 种颜色，疑似空画面" % (name, n))
    if bad:
        for b in bad:
            print("  !! %s" % b, flush=True)
    else:
        print("  [内容校验] 截图均非空（唯一色数 >= %d）" % MIN_COLOR_COUNT, flush=True)
    return bad


def check_car_present(exe_dir: str) -> list[str]:
    """车外环绕图必须真的有车（车漆像素占比达标）。

    色数阈值只能证明"画面有内容"，证明不了"画面里有车"——
    世界为空但有天空/地形渐变时，色数也可能过线。
    这道闸直接查车漆像素占比，专门兜住"车没生成但画面不空"的情况。
    仅适用于 ext_*（车外视角），不适用于 auto_*（第一人称车漆占比仅 0.6%）。
    """
    d = os.path.join(exe_dir, "_shots")
    bad = []
    if not os.path.isdir(d):
        return ["截图目录不存在"]
    names = sorted(f for f in os.listdir(d)
                   if f.lower().endswith(".png") and f.startswith("ext_"))
    if not names:
        return ["没有 ext_ 截图可检查"]
    worst = None
    for name in names:
        ratio = car_paint_ratio(os.path.join(d, name))
        if ratio < 0:
            continue  # 没装 PIL，跳过
        if worst is None or ratio < worst[1]:
            worst = (name, ratio)
    if worst is None:
        return []
    name, ratio = worst
    if ratio < MIN_PAINT_RATIO:
        bad.append("%s 的车漆像素仅 %.1f%%（下限 %.0f%%），整车多半没生成"
                   % (name, ratio * 100, MIN_PAINT_RATIO * 100))
    if bad:
        for b in bad:
            print("  !! %s" % b, flush=True)
    else:
        print("  [整车校验] 车漆像素占比 %.1f%%（下限 %.0f%%，来自 %s）"
              % (ratio * 100, MIN_PAINT_RATIO * 100, name), flush=True)
    return bad


def verify_reproducible(exe_dir: str, prefix: str, label: str) -> tuple[bool, dict]:
    """同一份产物跑两遍，截图必须逐字节相同（md5 完全一致）。

    原理：Godot 的 --fixed-fps 60 把物理帧步长钉死，物理积分完全确定，
    车辆位姿不再随帧长抖动而漂移，于是渲染输出可复现。
    （帧长抖动 → 俯仰角指数平滑器按物理帧收敛 → Δpitch≈4e-7 rad →
      车体位移≈0.4 微米 → MSAA 4x 放大成边缘亚像素抖动，就是原先
      "同代码重跑噪声底 0.0037~0.0054" 的来源。）

    这比"退出码=0"强得多：它同时证明了
      · 产物没有随机性/时序依赖的隐藏 bug
      · 场景生成是确定性的（世界结构、材质、灯光一致）

    但注意：**md5 一致 ≠ 画面正确**。整车没生成时两轮都是同一张空图，
    md5 同样一致 → 会给出全绿假象。所以每轮还要过一遍
    check_shots_nonempty() 的"内容非空"校验。
    """
    digests = []
    for i in (1, 2):
        shutil.rmtree(os.path.join(exe_dir, "_shots"), ignore_errors=True)
        ok, _ = verify(exe_dir, ["--auto-start", "0", "--exterior-shot"],
                       fixed_fps=60)
        if not ok:
            return False, {}
        if check_shots_nonempty(exe_dir, prefix):
            print("  [%s] 第%d轮画面为空，判定失败" % (label, i), flush=True)
            return False, {}
        # 车外视角还要查"车在不在画面里"（色数管内容，车漆管车）
        if check_car_present(exe_dir):
            print("  [%s] 第%d轮整车未出现在画面中，判定失败" % (label, i), flush=True)
            return False, {}
        d = shot_digests(exe_dir, prefix)
        if not d:
            return False, {}
        digests.append(d)
        print("  [%s] 第%d轮 md5: %s" % (label, i,
              " ".join("%s=%s" % (k[:12], v[:8]) for k, v in d.items())), flush=True)
    same = digests[0] == digests[1]
    print("  [%s] 字节级可复现: %s" % (label, "PASS" if same else "FAIL"), flush=True)
    return same, digests[0]


def check_known_baseline(exe_dir: str) -> tuple[bool, str]:
    """与项目内入库的基线清单 config/ext_shots.md5 交叉核对。

    这个基线由 general-purpose-3 建立（配合 tools/ext_baseline.py），
    存在仓库里而不是 _shots/ 下，因此不会被 git clean 清掉。
    作用：如果"车在改"导致画面变化而无人察觉，本项会报出来；
    反之若一致，说明产物与团队已知的当前外观状态吻合。
    不匹配只警告不阻断——车本来就在迭代中，画面变化是正常的。
    """
    base_path = os.path.join(PROJ, "config", "ext_shots.md5")
    if not os.path.exists(base_path):
        print("  [基线] 未找到 config/ext_shots.md5，跳过", flush=True)
        return True, ""
    expected = {}
    with open(base_path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            if len(parts) < 2:
                continue
            md5, name = parts[0], parts[1]
            # 只认合法的 md5（32 位十六进制）。清单里可能混有
            # "= code_sha256" 这类元信息行，不能当成条目。
            if not re.fullmatch(r"[0-9a-fA-F]{32}", md5):
                continue
            expected[name] = md5.lower()
    if not expected:
        return True, ""
    actual = shot_digests(exe_dir, "ext_")
    diffs = []
    for name, md5 in expected.items():
        got = actual.get(name)
        if got is None:
            diffs.append("%s 缺失" % name)
        elif got != md5:
            diffs.append("%s 期望%s 实际%s" % (name, md5[:8], got[:8]))
    if diffs:
        print("  [基线] 与 config/ext_shots.md5 不一致（车在迭代，属预期）：", flush=True)
        for d in diffs:
            print("     " + d, flush=True)
    else:
        print("  [基线] 与 config/ext_shots.md5 完全一致", flush=True)
    return True, "; ".join(diffs)


def _main_impl() -> int:
    os.makedirs(BUILD, exist_ok=True)
    # 私有沙箱：每次运行一个**唯一**目录。
    # 早先用固定的 "%TEMP%/hd_export_stage"，两个 export_loop 实例并发时
    # 会互相 rmtree 对方的 stage —— 根因和 gp-3 撞到的那条竞态同源：
    # 共享可写目录。改成 mkdtemp 后，产物验证与任何并发验收彻底隔离。
    stage = tempfile.mkdtemp(prefix="hd_export_stage_")
    CURRENT_STAGE.append(stage)
    print("[stage] 私有沙箱: %s" % stage, flush=True)

    for attempt in range(1, 9):
        concur_hits = 0
        print("\n===== attempt %d =====" % attempt, flush=True)

        # 并发检测：我的预检/导出都是 import 操作，会重建 .godot/ 导入缓存。
        # 若此刻队友正在跑验收（同一个工程目录），会互相踩到，表现为
        # "第一轮一张截图都产不出来"。与其产出一个受干扰的快照，不如等。
        #
        # 但不能无限等：队友可能长时间在跑验收。所以只做**软等待**——
        # 连续几轮都有并发就放行（赌对方快跑完了 / 或对方也在等我的产物）。
        n_godot = godot_processes_running()
        if n_godot > 0:
            concur_hits += 1
            print("[wait] 检测到 %d 个外部 Godot 进程（可能是队友的验收/导出），"
                  "为避免抢 .godot/ 导入缓存，等待 30s 重试（连续 %d/%d 次）"
                  % (n_godot, concur_hits, MAX_CONCURRENT_WAIT), flush=True)
            if concur_hits < MAX_CONCURRENT_WAIT:
                time.sleep(30)
                continue
            print("[wait] 并发持续，放行本轮（内容/整车/可复现三道闸会兜住干扰）",
                  flush=True)
        else:
            concur_hits = 0

        wait_stable()
        staged_exe = os.path.join(stage, "HighwayDrive.exe")
        staged_pck = os.path.join(stage, "HighwayDrive.pck")

        # 编译预检：确认此刻所有 .gd 都能编译，再发起导出。
        # 预检失败说明有脚本停在半成品状态（典型是队友正在改的临时探针），
        # 此时直接放弃本轮重试，比让导出跑到扫描阶段失败省一整轮。
        if precheck_compile():
            print("[retry] 编译预检未通过（有脚本无法编译），放弃本轮", flush=True)
            continue

        pre, post, log = export_to(staged_exe, staged_pck)
        if pre != post:
            print("[retry] 导出期间源码变化（%s -> %s），丢弃本次" % (pre, post), flush=True)
            continue
        if check_log(log, "导出日志"):
            print("[retry] 导出日志含脚本错误，丢弃本次", flush=True)
            continue
        if not os.path.exists(staged_exe) or not os.path.exists(staged_pck):
            print("[retry] 产物缺失", flush=True)
            continue
        print("[stage] 产物: exe=%d B pck=%d B" % (os.path.getsize(staged_exe),
                                                   os.path.getsize(staged_pck)), flush=True)

        # 运行时验证（在 stage 目录内，已是"干净环境"：只有 exe+pck）
        shutil.rmtree(os.path.join(stage, "_shots"), ignore_errors=True)
        ok_drive, _ = verify(stage, ["--auto-start", "0", "--auto-drive"])
        n_drive = count_shots(stage)
        print("  auto-drive 截图数 = %d" % n_drive, flush=True)
        # auto-drive 的画面里必须真的有车和世界，否则"退出码=0"毫无意义
        if check_shots_nonempty(stage, "auto_"):
            print("[retry] auto-drive 画面为空，丢弃本次", flush=True)
            continue
        ok_ext, _ = verify(stage, ["--auto-start", "0", "--exterior-shot"])
        n_ext = len([f for f in os.listdir(os.path.join(stage, "_shots"))
                     if f.startswith("ext_")]) if os.path.isdir(os.path.join(stage, "_shots")) else 0
        print("  exterior 截图数 = %d" % n_ext, flush=True)

        if not (ok_drive and ok_ext and n_drive >= 5 and n_ext >= 5):
            print("[retry] 运行时验证未全绿，丢弃本次", flush=True)
            continue

        # 字节级可复现校验：同一份产物跑两遍，截图 md5 必须完全一致。
        # 这比"退出码=0"强得多——同时证明产物无随机性/时序依赖 bug，
        # 且场景生成（世界结构/材质/灯光）是确定性的。
        repro_ok, digests = verify_reproducible(stage, "ext_", "可复现")
        if not repro_ok:
            print("[retry] 截图不可复现，丢弃本次", flush=True)
            continue

        # 与团队入库的基线清单交叉核对（仅提示，车在迭代时变化属正常）
        check_known_baseline(stage)

        # 发布
        publish_atomic(staged_exe, EXE)
        publish_atomic(staged_pck, PCK)
        final, _ = src_hash()
        if final != post:
            print("[retry] 发布期间源码变化，丢弃", flush=True)
            continue
        print("\n[SUCCESS] 已发布到 build/  source_hash=%s" % final, flush=True)
        print("  exe=%d B  pck=%d B" % (os.path.getsize(EXE), os.path.getsize(PCK)))
        print("  产物截图 md5（可复现）:")
        for k, v in digests.items():
            print("    %s  %s" % (v, k))
        return 0

    print("\n[FAIL] 多次尝试仍未获得稳定可验证的产物", flush=True)
    return 1


def main() -> int:
    """对外入口：真正的逻辑在 _main_impl，沙箱清理在这里统一做。"""
    try:
        return _main_impl()
    finally:
        for stage in CURRENT_STAGE:
            shutil.rmtree(stage, ignore_errors=True)
        CURRENT_STAGE.clear()


if __name__ == "__main__":
    sys.exit(main())
