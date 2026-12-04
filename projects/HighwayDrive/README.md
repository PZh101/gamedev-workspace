# HighwayDrive（公路驾驶）

第一视角驾驶室开车游戏，在弯曲的公路上无尽前行。

## 基本信息

- 引擎版本：Godot 4.2.2-stable
- 入口场景：`res://scenes/Main.tscn`
- 目标平台：Windows 桌面（暂未配置导出）
- 分辨率：1280×720

## 玩法

- 启动后进入**主菜单**：一级首页（开始游戏 / 游戏帮助 / 游戏设置 / 退出游戏，动态夜景公路背景），二级页面为关卡选择卡片（含自由驾驶）、分类帮助与设置；键盘 ↑↓ 选择、Enter 确认，Esc 逐级返回，首页按 Esc 或点"退出游戏"会弹出退出确认
- 当前关卡：
  - **唐僧取经路**：西行十万八千里（108000 里）功德圆满
  - **国道 G318**：5476 公里，山路多弯多坡、高山更多
- 屏幕顶部显示关卡里程进度，达到目标即**通关**（弹出结算：再来一次 / 返回主菜单）
- 游戏中按 **Esc** 暂停（继续行驶 / 返回主菜单）；也可选"自由驾驶"无目标闲逛
- 主菜单提供**游戏帮助**（游戏介绍 / 操作方式 / 关卡目标 / 驾驶提示 / 关于，左侧分类导航）；**游戏设置**支持显示模式（窗口 / 全屏 / 无边框全屏）、窗口尺寸与垂直同步，即时生效并保存到 `user://settings.json`
- 驾驶室固定第一视角，车辆**不会自动加速**：W/↑ 给油才有动力，松开靠惯性滑行，S/↓ 刹车可完全刹停，Space 拉起驻车锁死车辆
- 使用 ← / → 或 A / D 控制左右转向；方向盘转角有上限、松手自动回正，转向速率随车速变化
- 转向时驾驶室内的方向盘随转向力度同步转动，两侧后视镜实时呈现车辆后方与车身侧面
- 公路弯曲且无限循环，路面带车道虚线、两侧边线与行道树，没有障碍物
- 道路有宽度，碰到边界时速度下降且被限制在路面内；离开边界后逐渐恢复基础车速
- 道路带上下坡（正弦纵断面 + 限坡），车辆随坡度俯仰，上坡减速、下坡助推
- **沿路风景带（本次核心）**：按行驶里程把整圈公路切成连续风景段，随车行进程一段段变换，供驾驶者欣赏——草原花海 / 云杉林海 / 山乡人家 / 湖畔湿地 / 秋色长廊 / 金色田野 / 雪岭垭口 / 丹霞峡谷 / 古刹山门。每段的地面色板、树种与密度、树冠与草丛色调、野花密度、路侧地标都不同，段与段之间有平滑过渡带，闭环循环；屏幕顶部实时显示当前风景名
- 路侧地标为占位几何体：成片花田、白墙红顶村舍、湖面与芦苇、白色雪峰、秋色树林、风车、巨石群、中式亭阁，沿段分布在道路两侧
- 道路外为程序化地形：基础丘陵、大尺度高山、河流谷地与深切峡谷（崖壁露岩石、河岸沙土），河面有水体；路侧 180m 内保持低平开阔，远景用雾融入天色
- 公路与河流交汇处的谷地自动建桥（桥面栏杆、侧梁、桥墩），谷地与河水从桥下穿过
- 路侧分布 5 类植被（松树 / 阔叶树 / 钻天杨 / 灌木 / 岩石），位置、大小、朝向、颜色带受控随机变化，另有草丛与野花散布（均避开水面）

## 操作

| 按键 | 作用 |
|---|---|
| ← / A | 左转 |
| → / D | 右转 |
| W / ↑ | 油门（不给油没有动力，靠惯性滑行） |
| S / ↓ | 刹车（按住减速，可完全刹停） |
| Space | 驻车制动（拉起强减速后锁死，再按释放） |
| Esc | 暂停菜单 |

## 配置

所有数值集中在 `config/game_config.json`，修改后重启游戏生效。主要参数：

| 分组 | 参数 | 说明 |
|---|---|---|
| vehicle | `base_speed` / `min_speed` | 基础车速 / 越界后的最低车速（单位 m/s） |
| vehicle | `max_steer_angle` | 方向盘最大转角（弧度），决定转向极限 |
| vehicle | `steer_rate` / `steer_return_rate` | 打方向速度 / 松手回正速度 |
| vehicle | `max_yaw_rate` | 满舵时的航向角速率上限（弧度/秒），决定转向极限 |
| vehicle | `recovery_rate` | 离开边界后速度恢复速率 |
| boundary | `slowdown_factor` | 碰边界时的速度折减系数 |
| road | `width` / `curvature_amplitude` | 路宽 / 弯道曲率振幅 |
| road | `marker_spacing` / `tree_spacing` | 车道虚线 / 行道树间距（米） |
| terrain | `height_scale` / `mountain_height` | 基础丘陵 / 高山最大高差（米） |
| terrain | `cell_size` | 地形网格边长，越小越细腻 |
| terrain | `flatten_inner` / `flatten_outer` | 距路多少米内贴合路面 / 多少米外全野地（平滑过渡） |
| terrain | `flat_distance` | 路侧保持低平开阔的距离（米），远山只在此距离外逐渐抬升 |
| terrain | `ground_size`（road 段） | 地形网格边长，需覆盖闭环公路并留出远景 |
| terrain | `noise_seed` | 地形噪声种子，改数值即换一套山形水系 |
| terrain | `rivers` | 河流参数数组（走向 / 宽度 / 河床高程 / 水面宽度），type 为 canyon 时为窄深峡谷 |
| terrain | `grass_colors` / `dirt_color` / `rock_color` / `sand_color` / `water_color` | 草地色板 / 泥土 / 岩石 / 河岸沙土 / 水体颜色 |
| road_elevation | `waves` / `max_grade` | 纵断面正弦波 [整圈频率, 振幅] 数组 / 最大坡度（0.05 = 5%） |
| bridge | `height_threshold` / `pylon_spacing` | 路面与地形落差超过多少米建桥 / 桥墩间距（米） |
| vehicle | `slope_gravity` | 坡度重力系数，上坡减速 / 下坡助推的强度 |
| vehicle | `coast_drag` / `coast_drag_speed_coef` | 松油门后的滑行滚动阻力 / 风阻系数 |
| tuning_shop | `engines` / `brakes` / `equipped` | 发动机与刹车**模块表**（throttle_rate 油门加速度、brake_rate 刹车减速度等）+ 当前装备 ID。后续商城系统购买升级只需改写 `equipped` 即可切换动力总成 |
| levels | `goal_value` / `unit` / `meters_per_unit` | 关卡目标数值 / 单位 / 单位换算米数（108000里×500m=5.4万公里，想缩短通关可调小 meters_per_unit） |
| levels | `overrides` | 关卡配置覆盖（按键级覆盖 terrain / scenery / scenic_route / road / vehicle 等），实现关卡通关条件、路况与风景序列差异（G318 使用高山雪岭为主的风景序列） |
| scenery | `seed` | 植被随机种子（-1 为每次随机），>=0 时每局 scenery 一致 |
| scenery | `type_weights` | 各类植被出现权重，如 `{"pine":3,"broadleaf":3,"rock":1}` |
| scenery | `lateral_offset_min` / `lateral_offset_max` | 植被距路缘的横向偏移范围（米） |
| scenic_route | `seed` / `sequence` | 风景段随机种子 / 类型 ID 顺序（循环铺满整圈，关卡可覆盖） |
| scenic_route | `segment_length_min` / `segment_length_max` / `blend_length` | 单段长度范围 / 段间平滑过渡带长度（米） |
| scenic_route | `types` | 每类风景的 `label`（HUD 名）、`ground`（地面色板）、`tree_weights` / `tree_density` / `tree_palette`（树种、密度、树冠色）、`tuft_tint`（草色乘数）、`flower_chance`、`landmark` / `landmark_spacing`（地标类型与间距） |
| scenic_route | `landmark_density` / `landmark_lateral_min` / `landmark_lateral_max` | 地标密度系数 / 距路缘的横向分布范围（米） |
| camera | `mirror_viewport_size` | 后视镜副视口分辨率 |
| camera | `mirror_update_interval` | 每隔多少帧渲染一面后视镜（1 = 每帧轮流渲染一面，每面约 20Hz，整体 GPU 开销降为原来的 1/3；调大更省但镜子更卡） |
| debug | `enabled` | 是否输出调试日志 |

## 开发状态

当前为占位原型（Greyboxing）：纯色几何体搭建道路、车辆、驾驶室与沿路地标，优先验证转向手感、弯道体验与"行驶中两侧风景逐段变化"的观感，确认后再替换美术资源。

已修复的地形问题：距离场格子与道路空间哈希桶坐标系不一致导致整片地形被误判为"离路无限远"（形成绿色高墙、路面下方露出天空）；以及普通上坡路段被误判为跨谷大桥（沿路生成灰色桥墩墙）。桥位现仅由地形系统在跨河谷处统一标记。

## 视觉验证截图

`_shots/` 中保留了实际驾驶过程的 4 张截图，用于对照风景分段效果：`shot_02` 草原花海、`shot_08` 山乡人家、`shot_14` 湖畔湿地、`shot_16` 秋色长廊（地面、树冠、地标明显不同）。

另含主菜单 4 张截图（`menu_home` / `menu_levels` / `menu_help` / `menu_settings`），由调试参数自动生成：`Godot_..._win64.exe --path <项目> -- --menu-shot`。

## 启动验证

在仓库根目录执行：

```powershell
./tools/run_game.ps1 -Project HighwayDrive
```
