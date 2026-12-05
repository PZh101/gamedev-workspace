#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""HighwayDrive 驾驶舱自动验收脚本（无人值守）。

用法：
    python tools/verify_cockpit.py                # 全套回归（驾驶 + AR + 车外）
    python tools/verify_cockpit.py --mode drive   # 只跑自动驾驶 + 像素断言
    python tools/verify_cockpit.py --mode ar      # 只跑 AR 三态截图
    python tools/verify_cockpit.py --mode exterior# 只跑车外整车检查
    python tools/verify_cockpit.py --mode build   # 只验证已导出的 Windows 产物
    python tools/verify_cockpit.py --keep         # 保留旧截图（默认先清理）

流程（走真实玩家路径，不再直接跳场景）：
    1. 启动游戏 → 主菜单；
    2. 自动点击「开始游戏」→ 进入关卡选择页；
    3. 自动点击第一张关卡卡片 → 进入驾驶场景；
    4. 驾驶场景里自动踩油门/刹车/转向并逐步截图；
    5. 扫描控制台日志，出现脚本错误 / 解析错误 / add_child 失败即判 FAIL；
    6. 对截图做像素级断言：内饰是否真的渲染出来、AR 提示是否出现、仪表是否可见、
       整车是否紧凑完整、后视镜是否实时更新；
    7. 输出 PASS/FAIL 报告，退出码非 0 表示需要修。

这样改完代码只要跑一次脚本即可自检，不必手工点键盘。
"""

import argparse
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    print("[FAIL] 需要 Pillow：pip install pillow")
    sys.exit(2)

WORKSPACE = Path(__file__).resolve().parent.parent
PROJECT = WORKSPACE / "projects" / "HighwayDrive"
SHOTS = PROJECT / "_shots"
BUILD_DIR = WORKSPACE / "build"
ENGINE_DIR = WORKSPACE / "engine" / "godot-4.2.2-stable"

ERROR_PATTERNS = [
    ("SCRIPT ERROR", re.compile(r"SCRIPT ERROR")),
    ("Parse Error", re.compile(r"Parse Error")),
    ("add_child 失败", re.compile(r"add_child\(\) failed")),
    ("节点未入树", re.compile(r"Node not inside tree")),
    ("参数非法", re.compile(r"Invalid (?:call|get index|set index)")),
]


def find_godot() -> Path:
    if not ENGINE_DIR.is_dir():
        print(f"[FAIL] 找不到引擎目录：{ENGINE_DIR}")
        sys.exit(2)
    for name in ("Godot_v4.2.2-stable_win64_console.exe", "Godot_v4.2.2-stable_win64.exe"):
        candidate = ENGINE_DIR / name
        if candidate.exists():
            return candidate
    print(f"[FAIL] 目录里没有 Godot 可执行文件：{ENGINE_DIR}")
    sys.exit(2)


def clean_shots(patterns) -> None:
    if not SHOTS.is_dir():
        return
    for path in SHOTS.glob("*.png"):
        if any(path.name.startswith(p) for p in patterns):
            path.unlink()


def run_game(godot: Path, mode: str, fixed_fps: int = 0) -> str:
    """启动游戏并走完整玩家路径：主菜单 → 开始游戏 → 选关卡 → 驾驶。"""
    flags = ["--auto-start", "0"]
    if mode == "drive":
        flags.append("--auto-drive")
    elif mode == "ar":
        flags.append("--ar-shot")
    elif mode == "exterior":
        flags.append("--exterior-shot")
    else:
        raise ValueError(f"未知模式：{mode}")
    cmd = [
        str(godot),
        "--path",
        str(PROJECT),
        "--resolution",
        "1280x720",
    ]
    if fixed_fps > 0:
        # 固定帧步长：物理积分确定 → 车辆位姿确定 → 相机位姿确定，
        # 于是"同一份代码连跑两次"能逐字节一致，像素判据可以真的要求 0.00
        cmd += ["--fixed-fps", str(fixed_fps)]
    cmd += [
        "--",
        *flags,
    ]
    print("[RUN ]", " ".join(cmd))
    started = time.time()
    try:
        proc = subprocess.run(
            cmd,
            cwd=str(WORKSPACE),
            capture_output=True,
            text=True,
            timeout=240,
            encoding="utf-8",
            errors="replace",
        )
        log = (proc.stdout or "") + "\n" + (proc.stderr or "")
    except subprocess.TimeoutExpired:
        print("[FAIL] 游戏超时（240s）未退出")
        sys.exit(1)
    print(f"[TIME] 用时 {time.time() - started:.1f}s")
    return log


def check_log(log: str) -> list:
    problems = []
    for label, pattern in ERROR_PATTERNS:
        hits = [line for line in log.splitlines() if pattern.search(line)]
        if hits:
            problems.append((label, hits[:3]))
    return problems


def load(name: str):
    path = SHOTS / f"{name}.png"
    if not path.exists():
        return None
    return Image.open(path).convert("RGB")


def count_pixels(img, predicate) -> int:
    w, h = img.size
    px = img.load()
    total = 0
    for y in range(0, h, 2):
        for x in range(0, w, 2):
            if predicate(px[x, y]):
                total += 1
    return total


def is_dark(c) -> bool:
    return (c[0] + c[1] + c[2]) / 3 < 110


def is_sky(c) -> bool:
    r, g, b = c
    return b > r + 12 and b > 120 and r > 120


def is_cyan(c) -> bool:
    r, g, b = c
    return g > 150 and g > r + 40 and b > 110


def is_amber(c) -> bool:
    r, g, b = c
    return r > 200 and 120 < g < 215 and b < 120


def region(img, x0, y0, x1, y1):
    w, h = img.size
    return img.crop((int(w * x0), int(h * y0), int(w * x1), int(h * y1)))


def verify_menu_flow() -> list:
    """真实玩家路径：必须先出现主菜单，再出现关卡选择页，然后才有驾驶截图。"""
    fails = []
    home = load("auto_menu_home")
    if home is None:
        fails.append("主菜单截图缺失（auto_menu_home.png），自动验收没有从主菜单出发")
    levels = load("auto_menu_levels")
    if levels is None:
        fails.append("关卡选择页截图缺失（auto_menu_levels.png），没有走过「开始游戏 → 选择地图」")
    if home is not None and levels is not None:
        # 两张截图必须不同，说明确实翻页了而不是原地不动
        if list(home.getdata()) == list(levels.getdata()):
            fails.append("主菜单与关卡选择页截图完全相同，页面没有切换")
    return fails


def verify_cockpit(img) -> list:
    """内饰是否真的渲染出来：画面下 45% 应该被仪表台/方向盘占据，而不是一片天空。"""
    fails = []
    lower = region(img, 0.20, 0.55, 0.80, 1.0)
    total = lower.size[0] * lower.size[1]
    dark = count_pixels(lower, is_dark)
    sky = count_pixels(lower, is_sky)
    dark_ratio = dark / max(total, 1)
    sky_ratio = sky / max(total, 1)
    if dark_ratio < 0.15:
        fails.append(f"画面下方暗色占比仅 {dark_ratio:.1%}，内饰可能没渲染出来")
    if sky_ratio > 0.45:
        fails.append(f"画面下方天空占比 {sky_ratio:.1%}，座舱疑似缺失")
    return fails


def verify_instrument(img) -> list:
    """仪表组区域必须有刻度/数字被渲染出来。

    判据用**自适应亮度阈值**而不是固定阈值：
    仪表盘受场景光照影响很大（不同帧的绝对亮度能差 3 倍），
    固定阈值会在暗帧上误判。这里取区域内的中位亮度作基准，
    统计明显高于基准的像素——即"刻度/数字相对暗底板足够亮"，
    这才是"仪表被渲染出来了"的正确语义。
    """
    fails = []
    W, H = img.size
    px = img.load()

    def adaptive_bright(x0, y0, x1, y1):
        """返回区域内显著高于局部中位亮度的像素数。"""
        vals = []
        for y in range(int(y0 * H), int(y1 * H)):
            for x in range(int(x0 * W), int(x1 * W)):
                vals.append((px[x, y][0] + px[x, y][1] + px[x, y][2]) / 3)
        if not vals:
            return 0
        vals.sort()
        median = vals[len(vals) // 2]
        thr = median + 25
        return sum(1 for v in vals if v > thr)

    # 主表盘：刻度与数字（区域按实测标定，覆盖表盘与右侧数字屏）
    # 阈值 200：实测各帧在 190~1700 之间波动（受场景光照影响），
    # 200 能可靠区分"仪表渲染了"与"仪表是块黑板"两种情况。
    ticks = adaptive_bright(0.30, 0.485, 0.42, 0.595)
    if ticks < 200:
        fails.append(f"表盘刻度/数字过少（{ticks}），仪表可能未渲染")

    return fails


def verify_ar(img, kind: str) -> list:
    fails = []
    mid = region(img, 0.20, 0.30, 0.80, 0.72)
    pred = is_cyan if kind == "cyan" else is_amber
    hits = count_pixels(mid, pred)
    if hits < 40:
        fails.append(f"未在画面中部找到 {kind} 提示像素（命中 {hits}）")
    return fails


def verify_exterior(img, shot_name: str) -> list:
    """车外环绕图：验证"整台车紧凑完整"，而不是一堆散装零件。

    判据（针对红色车身漆 0.62,0.11,0.10）：
      1. 车身漆色必须成片出现——散装模型会出现大面积空洞（背景色）；
      2. 漆色不能铺满整幅图——铺满说明相机在车内或模型尺度失控；
      3. 画面下方要有地面（暗色或绿草地），说明车确实"落在地上"而不是悬空。
    """
    fails = []
    W, H = img.size
    px = img.load()

    paint = 0
    total = 0
    ground = 0
    bottom_total = 0
    for y in range(0, H, 3):
        for x in range(0, W, 3):
            total += 1
            r, g, b = px[x, y]
            # 车漆：偏暗的红（R 明显高于 G/B，且整体不亮）
            if 70 <= r <= 210 and g < 90 and b < 90 and r - g > 40:
                paint += 1
            if y > H * 0.72:
                bottom_total += 1
                # 地面：暗色路面或绿色草地
                if (r + g + b) / 3 < 120 or (g > r + 10 and g > 60):
                    ground += 1

    paint_ratio = paint / max(total, 1)
    ground_ratio = ground / max(bottom_total, 1)

    if paint_ratio < 0.02:
        fails.append(f"{shot_name}: 车漆像素仅 {paint_ratio:.1%}，车身可能没渲染出来")
    if paint_ratio > 0.75:
        fails.append(f"{shot_name}: 车漆铺满 {paint_ratio:.1%}，模型尺度或相机位置异常")
    if ground_ratio < 0.5:
        fails.append(f"{shot_name}: 画面下方地面占比仅 {ground_ratio:.0%}，车辆可能悬空")

    return fails


def verify_mirror_live(before, after) -> list:
    """两张不同时刻的截图，后视镜镜面区域必须有像素变化。

    曾经的真实缺陷：副视口降频轮询写成 `if interval > 1`，
    而配置里 interval=1，导致三面后视镜只在创建时渲染一次就永久冻结。
    静态截图看不出来，必须靠"同一区域跨时刻比对"才能发现。
    """
    fails = []
    if before is None or after is None:
        return ["后视镜对比缺少截图"]

    box = (830, 172, 990, 225)  # 车内后视镜镜面（1280x720 下的实测位置）
    pa = list(before.crop(box).getdata())
    pb = list(after.crop(box).getdata())
    if not pa:
        return ["后视镜镜面区域为空"]
    diff = sum(
        abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])
        for a, b in zip(pa, pb)
    ) / (len(pa) * 3)
    if diff < 0.5:
        fails.append(f"后视镜镜面跨时刻像素差仅 {diff:.2f}，画面疑似冻结")
    return fails


def verify_source_hygiene() -> list:
    """源码卫生检查：拦住会让 release 版崩溃的问题。

    实测教训：GDScript 不支持 `%g` / `%e` 等格式符。
    在编辑器/debug 下只是刷 `unsupported format character` 警告，
    但在 **release 导出模板里会一路刷屏并最终把进程打成段错误**
    （退出码 139），而 debug 版看起来一切正常 —— 这种问题极难靠手测发现。
    """
    fails = []
    script_dir = PROJECT / "scripts"

    # GDScript 的 % 格式化只支持 %s %d %f %x %c %o %v
    bad_fmt = re.compile(r"%[-+ #0-9.*]*[gGeE]")
    for path in sorted(script_dir.rglob("*.gd")):
        for i, line in enumerate(
            path.read_text(encoding="utf-8", errors="replace").splitlines(), 1
        ):
            code = line.split("##")[0]
            if "%%" in code:
                continue
            # 只在真正的格式化调用里找：% 后面紧跟字母，且前面不是中文/标识符
            for m in re.finditer(r"%(?![%sdfxco v])([-+ #0-9.*]*)([gGeE])", code):
                if re.search(r"[\w\u4e00-\u9fff]\s*%", code[: m.start()]):
                    continue  # 中文文案里的百分号，非格式化
                fails.append(
                    f"{path.relative_to(PROJECT)}:{i} 使用了 GDScript 不支持的格式符 "
                    f"{m.group(0)}（release 版会刷屏并段错误）"
                )
                break

    # Godot 4.2 不存在的 API（踩过的坑）
    for path in sorted(script_dir.rglob("*.gd")):
        for i, line in enumerate(
            path.read_text(encoding="utf-8", errors="replace").splitlines(), 1
        ):
            code = line.split("##")[0].strip()
            if code.startswith("#"):
                continue  # 纯注释行不算
            if "get_global_name()" in code:
                fails.append(
                    f"{path.relative_to(PROJECT)}:{i} 调用了 Godot 4.2 不存在的 "
                    f"Script.get_global_name()"
                )

    return fails


def verify_component_wiring() -> list:
    """组件装配完整性：每个组件文件都必须真的被装配器用上。

    这是本项目踩过的坑：`terrain/TerrainNoise.gd` 被拆出来后，
    主文件却仍在用自己的旧实现，新组件一行都没执行——
    看起来"拆了"，实际是死代码。所以这里反向检查：
    装配器里提到的组件 ↔ 目录里的组件文件，两边必须严丝合缝。
    """
    fails = []
    groups = [
        ("scripts/car", "scripts/CarBody.gd", "CarBody"),
        ("scripts/cockpit", "scripts/CockpitCamera.gd", "CockpitCamera"),
    ]
    for folder, assembler_path, assembler_name in groups:
        folder_p = PROJECT / folder
        asm_p = PROJECT / assembler_path
        if not folder_p.is_dir() or not asm_p.exists():
            continue

        asm = asm_p.read_text(encoding="utf-8")
        # 两种装配写法都要认：
        #   1) 数组表：[CarShell, "BodyShell"]（CarBody.part_order 用的就是这种）
        #   2) 直接实例化：_attach(InstrumentCluster.new(), "...")
        used = set(re.findall(r"\[(\w+),\s*\"", asm))
        used |= set(re.findall(r"[\(\s](\w+)\.new\(\)", asm))
        files = {p.stem for p in folder_p.glob("*.gd")}

        # 基类与数据源/工具类不算"应当被装配的部件"
        skip = {
            "CarPart", "CarDimensions", "SurfaceBuilder",
            "CockpitPart", "CockpitDimensions", "CockpitConfig",
        }
        orphans = files - used - skip
        for name in sorted(orphans):
            fails.append(
                f"{folder}/{name}.gd 存在但没有被 {assembler_name}.gd 装配 —— 可能是死代码"
            )

        missing = used - files
        for name in sorted(missing):
            # 组件可能在其它目录（如 scripts/CarBody.gd）
            elsewhere = [
                p for p in (PROJECT / "scripts").glob(f"{name}.gd")
            ]
            if elsewhere:
                continue
            fails.append(f"{assembler_name}.gd 装配了 {name}，但 {folder}/{name}.gd 不存在")

    fails.extend(verify_road_wiring())
    return fails


def verify_road_wiring() -> list:
    """道路组件装配完整性：scripts/road/ 下的部件必须真的被 RoadSystem.gd 用上。

    道路组件不像 car/cockpit 那样是同一种基类、装配器也不是数组表，
    所以单独判：scripts/road/*.gd 里每个"部件"都要在 RoadSystem.gd 的**代码**里
    被引用到（只写在注释里不算接线），反过来 RoadSystem.gd 提到的 Road* 类
    也必须真有对应的文件。
    """
    fails = []
    folder_p = PROJECT / "scripts" / "road"
    asm_p = PROJECT / "scripts" / "RoadSystem.gd"
    if not folder_p.is_dir() or not asm_p.exists():
        return fails

    asm = asm_p.read_text(encoding="utf-8")
    # 去掉注释行再找引用：注释里提到组件名不等于真的接线
    code = "\n".join(line.split("##")[0] for line in asm.splitlines())
    used = set(re.findall(r"\b(Road[A-Z]\w*)\b", code))
    used.discard("RoadSystem")
    files = {p.stem for p in folder_p.glob("*.gd")}
    # 基类与数据源/工具类不是"部件"，不参与装配检查
    skip = {
        "RoadPart", "RoadContext", "RoadConstants",
        "RoadRandom", "RoadLocationNames", "RoadSignature",
    }

    for name in sorted(files - used - skip):
        fails.append(
            f"scripts/road/{name}.gd 存在但没有被 RoadSystem.gd 装配 —— 可能是死代码"
        )
    for name in sorted(used - files - skip):
        fails.append(f"RoadSystem.gd 引用了 {name}，但 scripts/road/{name}.gd 不存在")
    return fails


def verify_build() -> list:
    """验证已导出的 Windows 产物能独立运行。

    这是"编译出来的版本是否真的能用"的判据：
      · exe 与 pck 都在；
      · 直接运行 exe（不带 --path），走真实玩家路径；
      · 进程正常退出（退出码 0），没有崩溃（139/3221225477）；
      · 产出截图证明确实跑起来了；
      · 日志里没有 SCRIPT ERROR / Parse Error。
    """
    fails = []
    # 产物可能直接放在 build/ 根下，也可能放在 build/<项目名>/ 子目录
    # （tools/build_game.ps1 用的是后者）
    candidates = [
        BUILD_DIR / "HighwayDrive.exe",
        BUILD_DIR / "HighwayDrive" / "HighwayDrive.exe",
    ]
    exe = next((p for p in candidates if p.exists()), candidates[0])
    pck = exe.with_suffix(".pck")

    if not exe.exists():
        return [f"未找到导出产物 {exe}，请先执行 tools/build_game.ps1 -Project HighwayDrive"]
    if not pck.exists():
        fails.append(f"未找到 {pck.name}（exe 与 pck 分离导出时必须同时存在）")

    # 把产物复制到**私有临时目录**再跑，不要就地使用 build/。
    # 原因：导出的 exe 会把截图写到自己所在目录的 _shots/ 下，
    # 而 tools/export_loop.py 的运行门禁也会 rmtree(build/_shots) 再重跑一遍。
    # 两者并发时会把对方刚产出的截图删掉 —— 本项目实测过：
    # 一次 --mode all 因并发导出只数到 3 张驾驶截图（应为 5 张）而误判 FAIL。
    # 复制到私有目录后，本检查与任何并发导出完全隔离。
    import shutil
    import tempfile

    sandbox = Path(tempfile.mkdtemp(prefix="hd_verify_build_"))
    sandbox_exe = sandbox / exe.name
    sandbox_pck = sandbox / pck.name
    try:
        shutil.copy2(exe, sandbox_exe)
        if pck.exists():
            shutil.copy2(pck, sandbox_pck)

        shots_dir = sandbox / "_shots"
        if shots_dir.is_dir():
            for p in shots_dir.glob("*.png"):
                p.unlink()

        cmd = [str(sandbox_exe), "--", "--auto-start", "0", "--auto-drive"]
        print("[RUN ]", " ".join(cmd))
        started = time.time()
        try:
            proc = subprocess.run(
                cmd,
                cwd=str(sandbox),
                capture_output=True,
                text=True,
                timeout=240,
                encoding="utf-8",
                errors="replace",
            )
            log = (proc.stdout or "") + "\n" + (proc.stderr or "")
            code = proc.returncode
        except subprocess.TimeoutExpired:
            fails.append("导出产物运行超时（240s）未退出")
            return fails

        print(f"[TIME] 用时 {time.time() - started:.1f}s  退出码 {code}")

        if code != 0:
            # 139 = SIGSEGV，3221225477 = 0xC0000005 访问违例
            if code in (139, -11, 3221225477, -1073741819):
                fails.append(f"导出产物崩溃退出（退出码 {code}）")
            else:
                fails.append(f"导出产物异常退出，退出码 {code}")

        for label, pattern in ERROR_PATTERNS:
            hits = [ln for ln in log.splitlines() if pattern.search(ln)]
            if hits:
                fails.append(f"导出产物日志出现「{label}」：{hits[0].strip()[:120]}")

        produced = (
            sorted(p.name for p in shots_dir.glob("auto_*.png"))
            if shots_dir.is_dir()
            else []
        )
        if len(produced) < 5:
            fails.append(f"导出产物只产出 {len(produced)} 张驾驶截图（应为 5 张）")

        return fails
    finally:
        shutil.rmtree(sandbox, ignore_errors=True)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--mode", choices=["drive", "ar", "exterior", "build", "all"], default="all"
    )
    parser.add_argument("--keep", action="store_true")
    parser.add_argument(
        "--fixed-fps",
        type=int,
        default=0,
        help="固定帧步长（如 60）。让每次运行的物理积分完全一致，"
        "截图可逐字节复现，像素判据才能真正要求 0.00",
    )
    args = parser.parse_args()

    godot = find_godot()
    if not args.keep:
        clean_shots(["auto_", "ar_accel", "ar_decel", "ext_"])

    # "all" 模式依次跑完整套回归
    modes = ["drive", "ar", "exterior", "build"] if args.mode == "all" else [args.mode]

    results = []
    for mode in modes:
        results.extend(run_suite(godot, mode, args.fixed_fps))

    print("\n=========== 验收结果 ===========")
    ok = True
    for passed, title, detail in results:
        mark = "PASS" if passed else "FAIL"
        print(f"[{mark}] {title}")
        if detail:
            print(f"       {detail}")
        ok = ok and passed
    print("=============================")
    print("总体结果：", "PASS" if ok else "FAIL")
    return 0 if ok else 1


def run_suite(godot: Path, mode: str, fixed_fps: int = 0) -> list:
    """跑一个模式的全套断言，返回结果列表。"""
    if mode == "build":
        fails = verify_build()
        results = []
        for f in fails:
            results.append((False, f"[build] {f}", ""))
        if not fails:
            results.append(
                (True, "[build] 导出产物独立运行正常（退出码 0，5 张截图，无脚本错误）", "")
            )
        return results

    log = run_game(godot, mode, fixed_fps)

    results = []
    problems = check_log(log)
    for label, hits in problems:
        results.append((False, f"[{mode}] 日志出现「{label}」", hits[0].strip()))
    if not problems:
        results.append((True, f"[{mode}] 控制台无脚本/引擎错误", ""))

    # 源码卫生：拦住会让 release 版崩溃的写法
    hygiene = verify_source_hygiene()
    for f in hygiene:
        results.append((False, f"[{mode}] {f}", ""))
    if not hygiene:
        results.append((True, f"[{mode}] 源码卫生检查通过（无不支持格式符/不存在API）", ""))

    # 组件装配完整性：不允许出现"拆了但没接线"的死代码组件
    wiring = verify_component_wiring()
    for f in wiring:
        results.append((False, f"[{mode}] {f}", ""))
    if not wiring:
        results.append((True, f"[{mode}] 组件装配完整（无死代码组件）", ""))

    # 真实玩家路径断言
    flow = verify_menu_flow()
    for f in flow:
        results.append((False, f"[{mode}] 玩家路径：{f}", ""))
    if not flow:
        results.append(
            (True, f"[{mode}] 玩家路径：主菜单 → 开始游戏 → 选择地图 → 驾驶 全程贯通", "")
        )

    if mode == "ar":
        cases = [
            ("ar_accel_light", "cyan"),
            ("ar_accel_full", "cyan"),
            ("ar_decel", "amber"),
        ]
        for name, kind in cases:
            img = load(name)
            if img is None:
                results.append((False, f"[{mode}] 截图缺失：{name}.png", ""))
                continue
            fails = verify_cockpit(img) + verify_ar(img, kind)
            for f in fails:
                results.append((False, f"[{mode}] {name}: {f}", ""))
            if not fails:
                results.append((True, f"[{mode}] {name}: 内饰与 {kind} 提示均正常", ""))
    elif mode == "exterior":
        for name in [
            "ext_01_front34",
            "ext_02_side",
            "ext_03_rear34",
            "ext_04_top",
            "ext_05_cabin",
        ]:
            img = load(name)
            if img is None:
                results.append((False, f"[{mode}] 截图缺失：{name}.png", ""))
                continue
            fails = verify_exterior(img, name)
            for f in fails:
                results.append((False, f"[{mode}] {f}", ""))
            if not fails:
                results.append((True, f"[{mode}] {name}: 整车紧凑完整，无散装感", ""))
    else:
        cases = [
            ("auto_01_accel", "cyan"),
            ("auto_02_cruise", None),
            ("auto_03_steer", None),
            ("auto_04_brake", "amber"),
            ("auto_05_parking", None),
        ]
        for name, kind in cases:
            img = load(name)
            if img is None:
                results.append((False, f"[{mode}] 截图缺失：{name}.png", ""))
                continue
            fails = verify_cockpit(img) + verify_instrument(img)
            if kind:
                fails += verify_ar(img, kind)
            for f in fails:
                results.append((False, f"[{mode}] {name}: {f}", ""))
            if not fails:
                results.append((True, f"[{mode}] {name}: 检查通过", ""))

        # 后视镜必须实时更新：跨时刻比对镜面区域
        mirror_fails = verify_mirror_live(load("auto_01_accel"), load("auto_04_brake"))
        for f in mirror_fails:
            results.append((False, f"[{mode}] {f}", ""))
        if not mirror_fails:
            results.append((True, f"[{mode}] 三面后视镜实时更新（非冻结画面）", ""))

    return results


if __name__ == "__main__":
    sys.exit(main())
