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
- **左舵座舱**：驾驶位在车身左侧，左侧 A 柱/车门离镜头近、右侧仪表台向副驾侧展开；仪表台顶部左右两块上盖之间留出仪表缺口，仪表组连同一圈台面同色包边嵌在缺口内（不是立在台面上的独立平板），下方有转向柱、副驾侧三只出风口与带旋钮的中控面板，两侧有门内饰板
- 方向盘正对驾驶员，盘面朝驾驶员一侧倾斜（盘下沿靠近身体），转向时盘体绕自身轴线转动
- 使用 ← / → 或 A / D 控制左右转向；方向盘转角有上限、松手自动回正，转向速率随车速变化
- 转向时驾驶室内的方向盘随转向力度同步转动，两侧后视镜实时呈现车辆后方与车身侧面
- **挡风玻璃 AR 抬头提示**：给油加速或刹车、滑行减速时，挡风玻璃内侧浮现半透明的"▲ 加速 / ▼ 减速"投影，下方一条连续进度条表示当前加减速强度（轻点油门只填一小段，地板油接近满条）；提示按真实纵向加速度触发（含坡度与护栏摩擦），带迟滞与淡入淡出，匀速度巡航时自动隐去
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
| cockpit | `steering_position` / `instrument_position` / `instrument_size` | 方向盘与仪表组在驾驶舱坐标系中的位置、仪表面板尺寸（原点是驾驶员眼睛，左舵横向偏置由脚本内 `CABIN_CENTER_X` 常量控制） |
| cockpit | `instrument_tilt_deg` | 仪表面板仰角，越大越"躺"、越朝向驾驶员 |
| cockpit | `ar_hud_position` / `ar_hud_tilt_deg` | AR 抬头提示在驾驶舱坐标系中的位置 / 与挡风玻璃的贴合倾角（越小越像平贴在玻璃上） |
| cockpit | `ar_hud_alpha` / `ar_hud_font_size` / `ar_hud_pixel_size` | 提示整体不透明度 / 字号 / 每像素对应的世界尺寸（三者共同决定投影大小与浓淡） |
| cockpit | `ar_hud_accel_threshold` / `ar_hud_decel_threshold` | 触发"加速 / 减速"提示的纵向加速度阈值（m/s²，加速为正、减速为负） |
| cockpit | `ar_hud_release_ratio` | 退出提示时阈值放宽的比例（迟滞防抖，0.45 表示保持态只需 45% 阈值即可继续显示） |
| cockpit | `ar_hud_bar_full_accel` | 进度条填满对应的加速度（m/s²），与各家发动机的 `throttle_rate` 对照调整 |
| cockpit | `ar_hud_bar_width` / `ar_hud_bar_height` / `ar_hud_bar_y` / `ar_hud_bar_base_alpha` | 进度条长度 / 高度 / 相对文字的纵向偏移 / 深色底槽不透明度（底槽保证在红色引擎盖或亮路面上都有对比） |
| cockpit | `ar_hud_color_accel` / `ar_hud_color_decel` | 加速（青绿，与红色引擎盖互补）/ 减速（琥珀黄，靠高明度与红色拉开）提示色 |
| debug | `enabled` | 是否输出调试日志 |

`config/location_names.csv` 是**单列**地名表（表头 + 71 行），供路牌文案使用。它必须配套一份
`config/location_names.csv.import`，内容声明 `importer="keep"` —— 让 Godot 原样保留该文件，
**不要按翻译表解析**（翻译表要求 ≥2 列，单列文件会被判 `line.size() <= 1` 而报导入 ERROR）。
该 `.import` 与 CSV 是成对的：删 CSV 必须同时删 `.import`，反之亦然。

## 开发状态

当前为占位原型（Greyboxing）：纯色几何体搭建道路、车辆、驾驶室与沿路地标，优先验证转向手感、弯道体验与"行驶中两侧风景逐段变化"的观感，确认后再替换美术资源。

已修复的地形问题：距离场格子与道路空间哈希桶坐标系不一致导致整片地形被误判为"离路无限远"（形成绿色高墙、路面下方露出天空）；以及普通上坡路段被误判为跨谷大桥（沿路生成灰色桥墩墙）。桥位现仅由地形系统在跨河谷处统一标记。

## 代码结构

全部程序化生成模块按**组件化**组织，分四层，每层都是"一份尺寸/常量数据源 + 一个基类 + 若干职责单一的部件 + 一个装配器"：

| 层 | 目录 | 装配器 | 负责 |
|---|---|---|---|
| 车身建模层 | `scripts/car/` | `CarBody.gd` | 车体外壳到细节的连续蒙皮与内饰 |
| 座舱配件层 | `scripts/cockpit/` | `CockpitCamera.gd` | 驾驶员看得见的近景配件 |
| 道路生成层 | `scripts/road/` | `RoadSystem.gd` | 路面、桥梁、植被、地标、路牌 |
| 地形生成层 | `scripts/terrain/` | `TerrainSystem.gd` | 丘陵高山、河流峡谷、道路走廊 |

这样"改一个尺寸只动一个文件"、"换一种车型只换部件"，不必在千行文件里翻找。

（下列只列生成/建模相关脚本，其余逻辑脚本未展开。）

```
scripts/
  CarBody.gd              车身装配器：只负责按顺序装配各部件，无几何代码
  CockpitCamera.gd        驾驶舱相机 + 座舱装配器：装配 + 转发，无几何代码
  RoadSystem.gd           道路装配器：只做装配与转发，不含几何
  TerrainSystem.gd        地形装配器：只做装配与转发，不含算法
  car/                    车身建模层
    CarDimensions.gd      车身尺寸的唯一数据源（常量 + 断面表 + 几何查询函数）
    SurfaceBuilder.gd     自算法线的三角网格构造器（各部件共用）
    CarPart.gd            部件基类 + 内饰材质库（统一 build() 入口、车漆材质、INTERIOR_* 常量与 *_material() 工厂；内饰改色只动这一个文件）
    CarShell.gd           车身外壳：引擎盖 / 翼子板 / 车门 / 后备箱连续蒙皮
    CarGreenhouse.gd      温室框架：车顶外皮 / 前后风挡封边 / 车顶边梁 / A/B/C 柱 / 门肩
    CarGlazing.gd         玻璃：风挡 / 侧窗 / 后窗
    CarWheels.gd          四个车轮：轮胎 / 轮辋 / 轮辐
    CarLighting.gd        灯具与前脸：前大灯 / 尾灯 / 格栅 / 前后保险杠
    CarInterior.gd        内饰总装：车顶内衬 / 立柱内饰 / 门板 / 地板 / 中控台 / 座椅
    CarRearCabin.gd      后舱内饰：后排座椅靠背 / 行李厢盖板 / 后侧内饰板 / 后围板（车身后半段原本是空的，红色车漆会从车内露出）
    CarDashboard.gd       仪表台总装：台面 / 软包 / 仪表罩座 / 通风与中控屏（横向缎面饰条尺寸暂放本文件的 TRIM_LINE_W / TRIM_LINE_LIFT，待并入 CarDimensions）
    CarCenterStack.gd     中控台总成：屏幕 / 外框 / 遮光罩 / 中央出风口 / 空调面板 / 旋钮 / 屏幕文字
    CarHvacPanel.gd       空调控制面板：面板底板 / 带刻度环的旋钮 / 按键
    CarDoorTrim.gd        门内饰板细节：扶手 / 储物袋 / 内饰门把手 / 扬声器网罩 / 腰线饰条
    CarSeatTrim.gd        座椅总成：坐垫 / 靠背 / 头枕 / 侧翼 / 分缝线
    CarDetails.gd         车身细节：分模线 / 门把手 / 轮眉 / 侧裙 / 腰线折痕
  cockpit/                座舱配件层
    CockpitDimensions.gd  座舱配件尺寸的唯一数据源（表盘 / 方向盘 / AR / 后视镜常量）
    CockpitConfig.gd      config 读取与 JSON→Godot 类型转换（vec2 / vec3 / color / number / integer）
    CockpitPart.gd        座舱组件基类：build(vehicle) 入口 + _mesh() / _label() 工具
    InstrumentCluster.gd  仪表组：指针表盘 + 刻度 + 数字屏，持有车速 / 转向 / 里程 / 碰撞状态
    SteeringWheel.gd      方向盘 + 转向柱
    ArHud.gd              挡风玻璃 AR 抬头提示（迟滞与淡入淡出状态机全封装在此）
    MirrorRig.gd          后视镜组：车内镜 + 左右侧镜，副视口降频轮询
  road/                   道路生成层
    RoadConstants.gd      道路沿线植被的外观规格（唯一数据源）
    RoadContext.gd        道路生成的共享上下文（纯数据：路基采样点 / 路宽 / 风景带 / 地形引用）
    RoadRandom.gd         确定性随机流：make_rng(stream) 派生各路独立流 + shuffle_with_rng
    RoadPart.gd           道路组件基类：build(ctx) 入口，组件之间互不持有引用
    RoadSurface.gd        路面本体：路面网格 + 边缘/中央标线 + 道路纵断面高程
    RoadBridges.gd        桥梁结构：落差超阈值处生成栏杆 / 侧梁 / 桥墩
    RoadVegetation.gd     路侧植被：乔木 / 灌木 / 岩石 + 草丛野花
    RoadLandmarks.gd      沿路地标：花田 / 村庄 / 湖泊 / 雪山 / 秋林 / 风车 / 石庭 / 宝塔
    RoadSigns.gd          路牌：沿路肩立的地名牌（白框 + 绿底 + 中文地名 + 立柱）
    RoadLocationNames.gd  地名数据源：从 CSV 读取地名供路牌使用
    RoadSignature.gd      纯 CPU 道路结构指纹（拆分前后比对用，不依赖渲染）
  terrain/                地形生成层
    TerrainConstants.gd   地形模块的固定尺度常量（唯一数据源）
    TerrainConfig.gd      地形配置快照（唯一配置数据源，一次读取全项目共用）
    TerrainNoise.gd       三层噪声的唯一持有者（基础丘陵 / 山脉遮罩 / 草地斑驳）
    TerrainHeightField.gd 高度场：野地高度与地形网格顶点高度表
    TerrainRiverField.gd  河流：曲线生成 + 空间哈希 + 最近河流查询 + 顶点级河流场
    TerrainRoadField.gd   道路距离场：路点空间哈希 + 沿路里程 + 四通道 + 走廊压平系数
    TerrainPalette.gd     顶点色板：草地斑驳 / 沿路风景带 / 陡坡岩石 / 泥土斑块 / 河岸沙土
    TerrainMeshBuilder.gd 地面网格组装：顶点 / 法线 / 顶点色 / 索引 / 材质，自建 "TerrainMesh" 子节点
    TerrainWaterBuilder.gd 水面网格：沿每条河流铺一条半透明水面带，自建 "RiverWater" 子节点
    TerrainSignature.gd   地形结构指纹（纯 CPU 计算，不依赖渲染，用于回归比对）
```

`CockpitCamera.gd` 现在**只是装配器 + 转发层**：它按固定顺序把 `CarBody` 与四个座舱组件装到车辆根节点上，
再把 `Main.gd` 送来的车速 / 转向 / 里程 / 碰撞 / 加速度信号分发给对应组件；
仪表组、方向盘、AR 提示、后视镜的几何与状态机都不再写在这个文件里。
`RoadSystem.gd` / `TerrainSystem.gd` 同理，只做装配与转发。

四个装配器都只剩几十行到一百多行，而它们各自取代的巨型文件是几百到一千多行
（`CockpitCamera.gd` 675 → 装配器 + `scripts/cockpit/` 7 个组件 1032 行、
`RoadSystem.gd` 1003 → 装配器 + `scripts/road/` 11 个组件 1336 行、
`TerrainSystem.gd` 585 → 装配器 + `scripts/terrain/` 10 个组件 1170 行；
旧行数均可对照 `git show HEAD:` 核实，`CarBody.gd` 是本轮新建的装配器，
原先 1246 行的车身实现已整体拆进 `scripts/car/`）——
**装配器只决定装配顺序，不含几何与算法**。

约定：
- **尺寸单一数据源**：车身尺寸读 `CarDimensions`，座舱配件尺寸读 `CockpitDimensions`，道路读 `RoadConstants`，地形读 `TerrainConstants`；组件内部不写死数值。
- **可调项走配置**：位置、倾角、配色、阈值等写进 `config/game_config.json`；`ConfigManager` 优先级高于代码默认值，
  代码里的常量只是兜底，改常量而不改 config 不会生效。
- **不碰父节点**：组件只在自己的节点下创建子网格，不给父节点（尤其车辆根节点）`add_child`，
  规避 Godot 的 "Parent node is busy setting up children" 报错。
- **装配入口唯一**：`CarBody.build()` / `CockpitPart.build(vehicle)` / `RoadPart.build(ctx)` 是唯一的装配入口，部件顺序即装配顺序。
- **组件互不持有引用**：跨部件的共享数据走各自的 Context / Constants，删一个组件不会牵动其它组件。
- **随机流固定派生**：道路生成用 `RoadRandom.make_rng(stream)` 按流号派生独立随机流（`seed + stream * 7919`），
  新增一类生成物不会挪动其它类别的随机序列；打乱顺序必须用 `RoadRandom.shuffle_with_rng`，
  不用 `Array.shuffle()`（Godot 4 无参版走全局 RNG，会丢掉可复现性）。
- **座舱组件自驱动**：`ArHud` 自己处理淡入淡出，`MirrorRig` 自己同步相机位姿与降频渲染；
  `CockpitCamera` 只做转发，不重复驱动同一状态，避免两处驱动导致不同步。

代码树按目录职责组织；新增/拆分组件时请同步更新本节。

## 视觉验证截图

`_shots/` 中保留了实际驾驶过程的 4 张截图，用于对照风景分段效果：`shot_02` 草原花海、`shot_08` 山乡人家、`shot_14` 湖畔湿地、`shot_16` 秋色长廊（地面、树冠、地标明显不同）。

> 该目录被 `.gitignore` 忽略，**一次 `git clean -xfd` 会整个清掉**。
> 这些图只用于人工目视对照；**可入库的字节级基线是 `config/ext_shots.md5`**（见下文「字节级基线」）。

另含主菜单 4 张截图（`menu_home` / `menu_levels` / `menu_help` / `menu_settings`），由调试参数自动生成：`Godot_..._win64.exe --path <项目> -- --menu-shot`。

另有挡风玻璃 AR 抬头提示 3 张截图：`ar_accel_light`（轻点油门，进度条约 1/3）、`ar_accel_full`（地板油，接近满条）、`ar_decel`（刹车减速，琥珀色），由调试参数自动生成：`Godot_..._win64.exe --path <项目> -- --ar-shot`。

车外环绕检查图 5 张（`ext_01_front34` ~ `ext_05_cabin`），用于验证"整台车是否紧凑完整、有没有拼装感"，
由调试参数自动生成：`Godot_..._win64.exe --path <项目> -- --exterior-shot`。

## 启动验证

在仓库根目录执行：

```powershell
./tools/run_game.ps1 -Project HighwayDrive
```

## 无人值守自动验收

驾驶舱与玩家路径的改动跑一次脚本即可自检，不必手工点键盘。脚本按 **模式** 组织，
可单独跑某一类检查，也可 `--mode all` 跑全套回归：

```powershell
python tools/verify_cockpit.py                # 等价于 --mode drive
python tools/verify_cockpit.py --mode ar      # 挡风玻璃 AR 提示
python tools/verify_cockpit.py --mode exterior# 车外环绕：整车紧凑度 / 是否悬空
python tools/verify_cockpit.py --mode build   # 导出产物独立运行验证
python tools/verify_cockpit.py --mode all     # 以上四类全跑
```

> **验收请统一加 `--fixed-fps 60`**：`python tools/verify_cockpit.py --mode all --fixed-fps 60`。
> 固定帧步长后物理积分确定，同一份代码连跑两次截图**逐字节一致**（md5 相同），
> 像素判据才能直接要求 **0.00**（见下文「像素级判定的确定性基线」）。
> 该参数默认 0 = 原有行为不变，不影响任何既有调用。

| 模式 | 校验内容 |
| --- | --- |
| `drive` | 真实玩家路径（主菜单 → 开始游戏 → 选择地图 → 驾驶）全程贯通；控制台零脚本/引擎错误；自动踩油门/刹车/转向并逐步截图断言仪表刻度、数字仪表盘、后视镜 |
| `ar` | `ar_accel_light` / `ar_accel_full` / `ar_decel` 三帧：进度条长度、颜色分区（加速青 / 减速琥珀）、内饰未被遮挡 |
| `exterior` | `ext_01_front34` ~ `ext_05_cabin`：车漆成片覆盖率（2%~75%）、画面下方地面占比（≥50%，抓悬空）、无散装拼装感 |
| `build` | 运行导出的 `build/HighwayDrive.exe`（**不带** `--path`，验证纯净环境）：退出码须为 0（非 139/3221225477 段错误）、日志零 `SCRIPT ERROR`、产出驾驶截图 |

另有两项**静态检查**，在每个模式的收尾阶段自动执行：

- **源码卫生**：拦截 GDScript 不支持的 `%g` / `%e` 格式符（debug 引擎下只是刷屏，
  **release 模板下会一路刷错误并把进程打成段错误**），以及 Godot 4.2 不存在的 `get_global_name()`。
- **组件装配完整性**：反向核对"装配器里提到的组件 ↔ 目录里实际存在的组件文件"，
  抓出**写完却没接线**的死代码组件。

任一项不通过即退出码非 0。`--keep` 保留截图供人工比对。

> ⚠️ **`--editor --import` 只在"没人同时跑验收 / 导出"的窗口里执行。**
> 它会重建 `.godot/` 导入缓存，与同时启动的游戏进程抢同一个工程目录，
> 表现为验收**第一轮一张截图都产不出来**（md5 报 `No such file or directory`），第二轮才正常。
> 判据：`--mode all` **连续两轮都 PASS** 才算通过；第一轮截图全缺多半是撞上了并发 import，重跑即可。

### 字节级基线（md5 清单，可入库）

固定帧步长下的判据本就是"逐字节一致"，所以**基线不需要存 PNG，存 md5 清单就够**：

```powershell
python tools/ext_baseline.py refresh   # 重跑一次 exterior，把当前 md5 写进清单
python tools/ext_baseline.py check     # 重跑一次 exterior，逐项比对（不匹配即 FAIL）
python tools/ext_baseline.py show      # 只打印清单内容
```

清单在 **`config/ext_shots.md5`**（纯文本，格式同 `md5sum`），记录 5 张 `ext_*.png` 的 md5。

**为什么放 `config/` 而不是 `_shots/`**：截图本体在 `projects/HighwayDrive/_shots/`，
而该目录被 `.gitignore` 忽略，**一次 `git clean -xfd` 就会被整个清掉**——
本项目的基线已经这样丢过一次。改成可入库的文本清单后：可 git diff、可 review、
能直接看出"哪张图的哈希变了"；5 张 PNG 约 570 KB → 清单 750 B。

**清单要跟着车一起刷新**：车改了就刷新基线（`refresh`），别让清单长期挂着过期的哈希。
实测刷新纪律很重要——02:12~02:17 期间 `scripts/car/` 连续改动
（`MirrorRig.gd` → `CarDimensions.gd` → 新增 `CarRearCabin.gd` → `CarDoorTrim.gd`），
期间刷的基线 **3 分钟后即失效**（`ext_01_front34` 从 `c8b74c84…` 变成 `a2598979…`）。
所以**刷新基线前要等源码静止**：既等 `scripts/car/` + `scripts/cockpit/` 的内容指纹连续一段时间不变，
也要确认**这期间没有新增组件文件**（文件名变了但内容指纹不变的情况，光看内容指纹发现不了）。
稳妥顺序是：**代码静止 → 提交入库 → 再 `refresh` 刷基线**。

**`refresh` / `check` 都带整车存在性检查**：md5 判据只能证明"两次跑出来的画面一样"，
**证明不了"画面里有车"**——若 `scripts/car/` 被误删导致整车没生成，两次跑出来的都是空场景，
md5 照样一致，会给出**假绿灯**。所以工具在比对前先查车漆像素占比（阈值 2%，与
`verify_cockpit.py` 的 exterior 检查同一套口径），不达标直接 FAIL，**拒绝把空场景写进基线**。

### 确定性回归：结构化快照比对（重构类改动的**主判据**）

`tools/compare_shots.py` 的像素比对只能给出"平均差多少"，且受 MSAA / SubViewport 时序与物理帧数抖动影响，
无法回答"**是哪一处**变了"。重构类改动应改用结构化快照比对：

```bash
python tools/check_scene_determinism.py                          # 同项目跑 2 次并比对
python tools/check_scene_determinism.py --runs 3                 # 跑 3 次，全部两两比对
python tools/check_scene_determinism.py --baseline <OLD目录> --project <NEW目录>   # 跨版本比对
```

> ⚠️ **跨版本比对（`--baseline`）目前会误报，先用 `--runs N`。**
> 组件化必然多出容器节点（如 `TerrainMeshBuilder` / `TerrainWaterBuilder`），
> 导致 Godot instance id 整体偏移 1，工具按**节点路径**比对就会把
> `RoadSigns/@Node3D@154` 与 `@155` 判成差异——**地形层零行为漂移也会 FAIL**。
> 手工把路径归一化（末段名 + `@\d+` → `@#`）后实测：地形网格
> `v=90601/1590400048 n=90601/2243385214 i=540000/262967486` 逐字段一致 ✅，
> 水面 `v=1684/2882746590 i=2526/3293441220` 一致 ✅。
> **归一化由工具侧修复中**；在那之前，跨版本等价性请用纯 CPU 结构指纹
> （`ROAD_SIG` / `TERRAIN_SIG`）与定点采样判定，见下文。

| 文件 | 作用 |
| --- | --- |
| `tools/dump_scene_state.gd` | 快照场景树：每个 Node3D 的 global_transform、网格顶点 / 索引哈希、材质关键属性、MultiMesh 实例变换 |
| `tools/compare_scene_state.py` | 比对两份快照，定位差异节点 |
| `tools/check_scene_determinism.py` | 一条命令跑完「快照 N 次 + 两两比对」；**自动把项目复制到仓库外的临时目录再跑**，避免并发编辑污染 |

**判定规则**（`check_scene_determinism.py` 的 docstring 里也写了）：
- **非车辆子树**（世界 / 道路 / 地形 / 景观 / 材质 / 网格）→ 要求**逐字节一致**，这是重构正确性的主判据；
- **车辆子树** → pitch 用容差 `Δ ≤ 1e-6 rad` 判定。**这个容差是给「车辆行为真实漂移」留的闸，不是用来吸收运行间抖动的**：
  本工具在「世界生成完成那一帧」取快照，物理帧数确定，同一份代码两次运行 Δpitch 实测为 **0**；
  而把 pitch 收敛速率从 `exp(-8.0*dt)` 改成 `exp(-6.0*dt)` 时 Δpitch = 4.07e-3 rad，工具立刻 FAIL。
- **整车没生成**（`Vehicle/CarBody` 缺失）→ **直接 FAIL**（退出码 4，不产出快照、不给假绿灯），
  这是"全绿假象"的防护。

实测灵敏度：改 `terrain.height_scale` 26→30 时，像素只动 0.0063~0.0188 平均差，
而结构化快照能**直接点名是哪个节点的哪个属性变了**（此处是 `RoadSystem/TerrainSystem/TerrainMeshBuilder/TerrainMesh`）；改车漆色则检出车辆子树 53 个节点差异。

### 组件化重构期间的安全阀

重构 `RoadSystem` / `TerrainSystem` 这类大文件时，导出产物很容易撞上中间态源码
（表现为 `Could not preload resource script "res://scripts/TerrainSystem.gd"`）。
仓库根目录的 `tools/auto_export.sh` 是守望循环：检测源码连续 25 秒不变 → 导出 →
校验零 `SCRIPT ERROR` → 独立连跑 3 次确认退出码为 0，最终产物才落到 `build/`。

### 像素级判定的确定性基线

**验收统一加 `--fixed-fps 60` 跑**：

```powershell
python tools/verify_cockpit.py --mode all --fixed-fps 60
```

固定帧步长后物理积分完全确定，位姿不再漂移，同一份代码连跑两次截图**逐字节一致**（md5 相同），
因此像素判据可以直接要求 **0.00**。

（不带 `--fixed-fps` 时并非 0：物理帧长随机器负载抖动 → 车辆俯仰角指数平滑器按物理帧收敛
→ Δpitch ≈ 4e-7 rad → 车体整体微移约 **0.4 微米** → 被 MSAA(4x) 放大成边缘亚像素抖动，
噪声底约 **0.0037~0.0054 平均差 / 277~686 差异像素**，且随机器负载浮动。
`--fixed-fps` 默认 0 = 原有行为不变，但**验收必须显式加 60**，否则判据会随机器负载漂。）

据此：
- **判据：加 `--fixed-fps 60` 后要求 0.00**（逐字节一致 / md5 相同）。
- 若差异像素上千、量级在 10 以上，几乎必然是**两份不同的代码**或**整车没生成**，
  而不是渲染噪声——先查源码是否处于重构中间态。
- **两路判据互补，不要合并**：像素判据管「画面是否逐字节一致」（加 `--fixed-fps 60` 后可要求 **0.00**），
  结构化快照管「**具体是哪个节点**变了」——改 `terrain.height_scale` 时像素只动 0.0063~0.0188 平均差，
  结构化快照能直接点名是 `RoadSystem/TerrainSystem/TerrainMeshBuilder/TerrainMesh`。
  重构类改动优先用结构化快照（见上文「确定性回归」），画面层面的逐字节一致性由本节负责。
- 组件内部的纯 CPU 结构指纹（`scripts/road/RoadSignature.gd`、`scripts/terrain/TerrainSignature.gd`）
  是更轻量的一路判据：把关键结构量压成一行可比较的字符串，不受 MSAA / SubViewport 时序影响，
  能给出"完全一致"的确定答案。道路侧已落地 `scripts/road/RoadSignature.gd`（纯 CPU），
  **拆分前后输出同一行**：
  ```
  ROAD_SIG 采样点=5587 路宽=12.000000 闭环总长=12568.560853 起点=2000.000000,0.000000,0.000000 起始朝向=3.134450 明细行=511 明细sha256=e72078a3c69a940a24210c809e5344f64c45f7035aefcbab318716c8bdbb7a29
  ```
  该 sha256 覆盖 237 个 MultiMesh 分组（每个实例的变换哈希）、172 个 Mesh（顶点 / 颜色）、
  42 个路牌文字、风景带逐段参数；配套的逐项数字——采样点数 5587 / 路宽 12.00000 /
  闭环总长 12568.56085 / 237 条分类实例清单 / 172 个 MeshInstance3D / 9682 个 MultiMesh 实例 /
  42 块路牌 Label3D——同样全部一致。
  工具同时适配拆分前 / 拆分后两种布局（`get_property_list()` 探测成员 + 递归遍历子树跳过
  TerrainSystem + 分组排序后拼串），任何人跑一次游戏就能复现这一行。
  `scripts/terrain/TerrainSignature.gd` 同理，地形侧另有 `TERRAIN_SIG` 指纹行（附 157 行
  `TERRAIN_DETAIL` 明细）用于同样的比对。

