# HighwayDrive（公路驾驶）

第一视角驾驶室开车游戏，在弯曲的公路上无尽前行。

## 基本信息

- 引擎版本：Godot 4.2.2-stable
- 入口场景：`res://scenes/MainMenu.tscn`
- 目标平台：Windows / Linux（x86_64）/ Android（arm64-v8a，minSdk 21，targetSdk 34）
- 分辨率：1280×720
- 第三方依赖：`addons/godot-sqlite`（Godot SQLite GDExtension v4.3，MIT 许可，`compatibility_minimum = 4.1`）。已裁剪为只保留 Windows x86_64 / Linux x86_64 / Android arm64+x86_64 的 debug 与 release 库；三平台导出均需这些二进制，缺一个该平台就无法加载

## 玩法

- 启动后进入**主菜单**：一级首页（开始游戏 / 排名 / 游戏帮助 / 游戏设置 / 退出游戏，动态夜景公路背景），二级页面为关卡选择卡片（含无尽公路）、历史排名、分类帮助与设置；键盘 ↑↓ 选择、Enter 确认，Esc 逐级返回，首页按 Esc 或点"退出游戏"会弹出退出确认
- 当前关卡（真实里程口径：一圈约 12.6 km，一局约 12 分钟）：
  - **G1**：西行取经，目标 20 公里（约 1.6 圈），功德圆满
  - **G2**：翻山越岭，目标 20 公里（约 1.6 圈），山路多弯多坡、高山更多
- 屏幕顶部显示关卡里程进度，达到目标即**通关**（弹出结算：再来一次 / 返回主菜单）
- 游戏中按 **Esc** 暂停（继续行驶 / 驾驶设置 / 返回主菜单）；也可选**无尽公路**无目标行驶：没有油耗、服务区与倒车，唯一机制是**车损**——贴道路边缘刮蹭时按当前车速扣车辆健康，健康归零即游戏结束（弹出重新开始 / 返回主菜单）
- 主菜单提供**游戏帮助**（游戏介绍 / 操作方式 / 关卡目标 / 驾驶提示 / 关于，左侧分类导航）；**游戏设置**支持显示模式（窗口 / 全屏 / 无边框全屏）、窗口尺寸与垂直同步，即时生效并保存到 `user://settings.json`
- **历史排名**：主菜单「排名」页从 SQLite 查询每局结算记录，按总分 → 用时排序展示 Top 20，可筛选「全部 / G1 / G2 / 无尽公路」；显示得分、星级、里程、用时与日期
- 驾驶室固定第一视角，车辆**不会自动加速**：W/↑ 给油才有动力，松开靠惯性滑行，S/↓ 刹车可完全刹停；关卡模式**停稳后继续按住 S/↓ 即倒车**（倒车速度上限约 14 km/h，仪表显示 R、左上角标注「[倒车]」），方便倒进观景台或退出窄位；无尽公路禁用倒车，按住刹车只保持静止；Space 拉起驻车锁死车辆
- **左舵座舱**：驾驶位在车身左侧，左侧 A 柱/车门离镜头近、右侧仪表台向副驾侧展开；仪表台顶部左右两块上盖之间留出仪表缺口，仪表组连同一圈台面同色包边嵌在缺口内（不是立在台面上的独立平板），下方有转向柱、副驾侧三只出风口与带旋钮的中控面板，两侧有门内饰板
- 方向盘正对驾驶员，盘面朝驾驶员一侧倾斜（盘下沿靠近身体），转向时盘体绕自身轴线转动
- 使用 ← / → 或 A / D 控制左右转向；方向盘转角有上限、松手自动回正，转向速率随车速变化
- 转向时驾驶室内的方向盘随转向力度同步转动，两侧后视镜实时呈现车辆后方与车身侧面
- **挡风玻璃 AR 抬头提示**：给油加速或刹车、滑行减速时，挡风玻璃内侧浮现半透明的"▲ 加速 / ▼ 减速"投影，下方一条连续进度条表示当前加减速强度（轻点油门只填一小段，地板油接近满条）；提示按真实纵向加速度触发（含坡度与护栏摩擦），带迟滞与淡入淡出，匀速度巡航时自动隐去
- 公路为**双向四车道**：中央双黄虚线分隔对向车流，同向车道之间为白虚线，两侧白实线为路缘线；起步停在右侧内侧车道中心，不会压线。公路弯曲且无限循环，没有障碍物
- 道路有宽度，碰到边界时速度下降且被限制在路面内；离开边界后逐渐恢复基础车速
- 道路带上下坡（正弦纵断面 + 限坡），车辆随坡度俯仰，上坡减速、下坡助推
- **沿路风景带（本次核心）**：按行驶里程把整圈公路切成连续风景段，随车行进程一段段变换，供驾驶者欣赏——草原花海 / 云杉林海 / 山乡人家 / 湖畔湿地 / 秋色长廊 / 金色田野 / 雪岭垭口 / 丹霞峡谷 / 古刹山门。每段的地面色板、树种与密度、树冠与草丛色调、野花密度、路侧地标都不同，段与段之间有平滑过渡带，闭环循环；屏幕顶部实时显示当前风景名
- 路侧地标为占位几何体：成片花田、白墙红顶村舍、湖面与芦苇、白色雪峰、秋色树林、风车、巨石群、中式亭阁，沿段分布在道路两侧
- 道路外为程序化地形：基础丘陵、大尺度高山、河流谷地与深切峡谷（崖壁露岩石、河岸沙土），河面有水体；路侧 180m 内保持低平开阔，远景用雾融入天色
- 公路与河流交汇处的谷地自动建桥（桥面栏杆、侧梁、桥墩），谷地与河水从桥下穿过
- 路面被地形深埋的路段自动开**山体隧道**：绿色山体外壳罩住路堑，两端为混凝土洞口门框，内部是拱形管壁与顶部照明灯带；选址取全圈埋深最大的两处（各约 220m），其余路段仍是路堑，保证沿途风景不会被长时间遮住
- 路侧分布 5 类植被（松树 / 阔叶树 / 钻天杨 / 灌木 / 岩石），位置、大小、朝向、颜色带受控随机变化，另有草丛与野花散布（均避开水面）
- **风景观景点打卡**：每条风景带在路侧设一处观景台（平台 / 长椅 / 标牌 / 金色信标，选址避开桥位、隧道与水面）。驶入观景台判定圈会提示，**可直接驶离路面开上观景台，停稳后按 E 拍照收录**，中央弹出收录卡片，右上角显示「观景点 x/y」进度；进度按关卡存入 `user://scenic_progress.json`，下次进入同一关卡继续累计
- **燃油与服务区（关卡模式）**：50 L 油箱，按 100 km/h 满油门标定真实续航约 **600 公里**（约 8.3 L/100km）。每条风景带在另一侧设一处服务区（雨棚 / 立柱 / 油泵 / 站牌）。**停稳在服务区内自动加油**（约 45 L/min，加满约 67 秒）；剩余 6 L 时油量条转琥珀色；耗尽后进入跛行模式（动力降至 25%，最高车速限制 80 km/h），需开到服务区补给。无尽公路由 `endless.overrides` 关闭 `fuel.enabled`，不生成服务区、不消耗燃油、不显示油量条
- **车损（无尽公路）**：贴着道路边缘刮蹭时，每物理帧按当前车速扣健康度（`damage.scrape_damage_per_mps × |v|`），车速越快扣得越快；低速轻蹭不扣血。右下角显示「车辆健康」条（绿 → 琥珀 → 红），归零后暂停并弹出「车辆损毁 · 行程结束」，可重新开始或返回主菜单
- **设施停车区**：观景点与服务区的判定圈内，护栏边界自动让开（其余路段仍限制在路面内），车辆可正常驶下公路停进设施；驶出判定圈后护栏重新生效。公路与停车区之间铺有**与路面同色的沥青引道**（入口处的白色边线被压在沥青下），不再隔着一条草带
- **车机屏导航**：中控屏两行实时显示「下一个服务区」与「下一个未收录观景点」的沿路距离（按闭环里程计算，越过整圈自动回绕；到达显示「已到达」，观景点全部收录后显示「已全部收录」），不再显示沿途天气。无尽公路没有服务区，主行改为下一个观景点、副行标注「无尽公路」
- **车道方向箭头**：每条车道中心按固定间距画白色平面箭头，右侧两车道（玩家起步一侧）指向沿路前进方向、左侧两车道反向，顺箭头行驶即可避免走反；间距由 `road.arrow_spacing` 控制，箭头只是地面标记，不参与驾驶判定
- **交通车辆**：路面上按密度维持一批车辆，右侧车道与玩家同向、左侧车道对向。车型按 `traffic.model_replace_ratio`（默认 0.6）随机抽取：**带 `model` 路径的车型用导入的低模**（`police_car` 警车 / `road_roller` 压路机，位于 `assets/models/`），其余用占位几何体（suv / van），加载失败自动回退占位体。车辆只在生成窗口**远端**（约 0.85~1.0 倍 `spawn_ahead_m`）的雾中生成，玩家看到的是由远及近的过程，不会在视野中凭空出现
- **车流按真实交通规则行驶**（IDM 跟车模型）：每辆车实时感知正前方最近的一辆车（含玩家），按车距自动加减速——车距越近减得越狠，远了才重新提速到自己的巡航车速；前车明显慢于自己时会**择空车道变道绕行**，绕完再慢慢并回原车道。因此车流是活的，不会像轨道模型那样全车匀速直行
- **碰撞按一维动量守恒结算**（`traffic.collision.player_mass` / 各车型 `mass` / `restitution`）：追尾与正面碰撞沿纵向交换动量，重车（如压路机）会让玩家被撞退更多；侧刮则沿横向法向互推 + 少量纵向摩擦，两车各自修正回车道。接触按**归一化穿透深度**区分追尾与侧刮。只扣驾驶分，不扣健康度、不会结束游戏，一次接触只记一次；玩家停在观景点 / 服务区判定圈内时不做碰撞判定
- **被撞的车会失控但会恢复**：被撞后立刻进入失控状态——先急刹掉速（`traffic.impact.brake_decel`）、车身被撞偏一点，随后自己修正回车道、重新汇入车流并恢复到巡航车速，而不是被改写成恒定速度后永远直行
- **结算评分与金币**：通关或车辆损毁时弹出结算层，按「里程 / 用时 / 驾驶」三项加权算总分并给 1~3 星（未通关不给星），同时按里程、本局新收录观景点与星级发放金币；破纪录（星级 / 用时 / 平均车速）会在结算层标注。最佳成绩、单局历史与金币余额存入 SQLite（`user://progress.db`，由 `scripts/gameplay/ProgressStore.gd` 统一读写），中断退出不结算、不发币
- **驾驶设置**：主菜单与暂停菜单均有入口，分「动力 / 油耗 / 设施 / 按键 / 视角」五页：油门加速度、最高车速、刹车强度、倒车限速、油耗倍率、油箱容量、加油速度、低油阈值、每段服务区数量、服务区偏移与判定半径、观景点开关、8 个功能键改绑（冲突提示）、默认视角、FOV、追尾距离/高度、环视灵敏度。设置自动保存到 `user://driving_settings.json`；动力/油耗/按键/视角即时生效，服务区分布等生成期参数需重新开始本关
- **停车环视**：驻车停稳后按住鼠标右键拖动，可 360° 绕车查看四周，滚轮拉近拉远；松开右键平滑回到原驾驶舱/追尾视角，车辆朝向与档位不受影响

## 操作

| 按键 | 作用 |
|---|---|
| ← / A | 左转 |
| → / D | 右转 |
| W / ↑ | 油门（不给油没有动力，靠惯性滑行） |
| S / ↓ | 刹车（按住减速，可完全刹停；关卡模式停稳后继续按住即倒车，无尽公路不可倒车） |
| Space | 驻车制动（拉起强减速后锁死，再按释放） |
| E | 拍照收录观景点（需停稳在观景台内） |
| C | 切换驾驶舱 / 追尾视角 |
| 鼠标右键（驻车停稳时） | 按住拖动绕车环视，滚轮缩放，松开回正 |
| Esc | 暂停菜单（继续行驶 / 驾驶设置 / 返回主菜单） |
| 触屏：左下 ◀ / ▶ | 左右转向；手指可从一侧滑到另一侧直接换向 |
| 触屏：右下 油门 / 刹车 | 按住给油 / 刹车；停稳后继续按住刹车即倒车 |
| 触屏：右侧 暂停 / 视角 / 拍照 / 手刹 | 点按对应功能 |
| 触屏：画面中上部单指拖动 | 驻车停稳后绕车环视；双指捏合缩放 |
| Android 返回键 | 设置 → 结算 → 暂停 → 打开暂停，逐级返回；主菜单首页弹退出确认 |

以上驾驶按键均可在「驾驶设置 → 按键」中改绑（暂停键也可改，默认 Esc），设置随 `user://driving_settings.json` 保存。

## 触屏控件

- 默认只在移动端或触摸屏设备显示；桌面调试可用 `--touch-controls` 强制显示，`--no-touch-controls` 关闭。
- 支持多指同时操作（转向 + 油门/刹车）；按到按钮后手指滑到另一个转向键会直接换向。
- 驻车停稳后，在画面中上部空白区单指拖动环视、双指捏合缩放；触点落在虚拟按键上不会触发环视。
- 布局常量在 `scripts/touch/TouchConstants.gd`，可调项在 `config/game_config.json` 的 `touch` 组。
- 桌面自检：

```powershell
./engine/godot-4.2.2-stable/Godot_v4.2.2-stable_win64_console.exe --path projects/HighwayDrive --fixed-fps 60 -- --touch-controls --touch-shot
```

会模拟两指「右转 + 油门」、手刹点按、触摸环视、暂停与返回键恢复，输出
`TOUCH_SELFTEST PASS/FAIL` 并截图到 `_shots/touch_01_pressed.png` ~ `touch_04_look.png`。

## 配置

所有数值集中在 `config/game_config.json`，修改后重启游戏生效。主要参数：

| 分组 | 参数 | 说明 |
|---|---|---|
| vehicle | `base_speed` / `min_speed` | 基础车速 / 越界后的最低车速（单位 m/s） |
| vehicle | `max_steer_angle` | 方向盘最大转角（弧度），决定转向极限 |
| vehicle | `steer_rate` / `steer_return_rate` | 打方向速度 / 松手回正速度 |
| vehicle | `max_yaw_rate` | 满舵时的航向角速率上限（弧度/秒），决定转向极限 |
| vehicle | `recovery_rate` | 离开边界后速度恢复速率 |
| vehicle | `body_source` | 车身来源：`procedural` = 原程序化占位车身；`glb` = 用 `assets/models/conceptcar_2011` 替换**车外**外观（座舱、仪表、方向盘、AR、后视镜保留） |
| vehicle | `imported_body` | GLB 车身的 `path` / `scale` / `rotation_deg` / `offset` / `target_length`；按包围盒自动居中并让轮胎贴地，加载失败自动回退程序化车身 |
| boundary | `slowdown_factor` | 碰边界时的速度折减系数 |
| road | `width` / `lanes` / `curvature_amplitude` | 路宽 / 车道数（4 = 双向四车道，决定车道分界虚线）/ 弯道曲率振幅 |
| road | `marker_spacing` / `tree_spacing` | 车道虚线 / 行道树间距（米） |
| road | `center_line_width` / `center_line_gap` | 中央双黄线的单线宽 / 两条线之间的间距（米） |
| road | `center_line_dashed` | 中央双黄线是否用虚线（`false` 切回双实线） |
| road | `arrow_spacing` | 车道方向箭头的组间距（米，`0` 关闭箭头） |
| terrain | `height_scale` / `mountain_height` | 基础丘陵 / 高山最大高差（米） |
| terrain | `cell_size` | 地形网格边长，越小越细腻 |
| terrain | `flatten_inner` / `flatten_outer` | 距路多少米内贴合路面 / 多少米外全野地（平滑过渡） |
| terrain | `flat_distance` | 路侧保持低平开阔的距离（米），远山只在此距离外逐渐抬升 |
| terrain | `ground_size`（road 段） | 地形网格边长，需覆盖闭环公路并留出远景 |
| terrain | `noise_seed` | 地形噪声种子，改数值即换一套山形水系 |
| terrain | `rivers` | 河流参数数组（走向 / 宽度 / 河床高程 / 水面宽度），type 为 canyon 时为窄深峡谷 |
| terrain | `grass_colors` / `dirt_color` / `rock_color` / `sand_color` / `water_color` | 草地色板 / 泥土 / 岩石 / 河岸沙土 / 水体颜色 |
| terrain | `water_surface_lift` | 水面比河床高多少米（0.0 = 与地面高程零距离；调大水面会离地悬浮） |
| viewpoints | `enabled` / `mileage_fraction` / `lateral_offset` | 观景点开关 / 在风景段内取点的里程比例 / 距路缘的横向偏移（米） |
| viewpoints | `zone_radius` / `stop_speed_max` | 观景点判定半径（米） / 视为停稳的最高车速（m/s） |
| fuel | `enabled` / `capacity` | 燃油机制开关 / 油箱容量（升，默认 50 L） |
| fuel | `base_drain` / `speed_drain` / `throttle_drain` | 每秒基础消耗 / 随车速（按基准车速归一）追加的消耗 / 满油门追加的消耗（L/s；100 km/h 满油门约 0.00232 L/s，满油续航约 600 km） |
| fuel | `drain_scale` | 油耗总倍率（设置页「油耗倍率」直接改写它，1.0 = 原始消耗） |
| fuel | `refuel_rate` / `low_threshold` / `limp_power_scale` / `limp_max_speed` | 加油速度（L/s，0.75 ≈ 45 L/min） / 低油提示阈值（L） / 耗尽后的动力缩放 / 跛行最高车速（m/s，22.22 ≈ 80 km/h） |
| fuel | `service_fraction` / `service_per_segment` | 服务区在风景段内的取点里程比例 / 每段服务区数量（0 关闭、1 默认、2 加密；需重新生成本关） |
| fuel | `service_lateral_offset` / `service_zone_radius` / `stop_speed_max` | 服务区距路缘横向偏移（米） / 判定半径（米） / 视为停稳的最高车速（m/s） |
| damage | `enabled` / `max_health` | 车损开关 / 最大车辆健康度 |
| damage | `impact_damage_per_mps` | 刚撞上护栏时按每 1 m/s 车速一次性扣的健康度 |
| damage | `scrape_damage_per_mps` / `min_speed` | 持续刮蹭时每秒按每 1 m/s 车速扣的健康度 / 低于该车速不扣血（m/s） |
| endless | `overrides` | 无尽公路的配置覆盖：默认关闭燃油与服务区、禁用倒车、开启车损 |
| camera | `fov` / `default_chase` | 视野角 / 进入驾驶时是否默认追尾视角（false = 驾驶舱） |
| camera | `chase_offset` / `chase_look_height` | 追尾机位 [x, 高度, 距离] / 追尾注视点高度（米） |
| camera | `look_distance` / `look_pitch_deg` / `look_sensitivity` | 停车环视初始距离（米） / 俯角（度） / 拖动灵敏度 |
| camera | `look_zoom` / `look_zoom_min` / `look_zoom_max` | 环视是否允许滚轮缩放 / 最近距离 / 最远距离（米） |
| road_elevation | `waves` / `max_grade` | 纵断面正弦波 [整圈频率, 振幅] 数组 / 最大坡度（0.05 = 5%） |
| bridge | `height_threshold` / `pylon_spacing` | 路面与地形落差超过多少米建桥 / 桥墩间距（米） |
| tunnel | `count` / `target_length` / `min_length` | 隧道处数 / 单段目标长度 / 最短可接受长度（米） |
| tunnel | `placement_threshold` / `min_bury` / `separation` | 建隧道的埋深门槛 / 窗口两端允许的最低埋深 / 两段隧道之间的最小间隔（米） |
| tunnel | `mound_half_width` / `mound_lift` | 山体外壳的半宽 / 山顶比原始地形高出的高度（米） |
| tunnel | `wall_margin` / `arch_height` / `portal_scale` / `portal_depth` | 管壁比路面每侧多出的宽度 / 拱顶高度 / 洞口框放大比例 / 洞口框厚度（米） |
| tunnel | `light_spacing` | 隧道顶部灯带间距（米） |
| vehicle | `slope_gravity` | 坡度重力系数，上坡减速 / 下坡助推的强度 |
| vehicle | `reverse_enabled` / `reverse_max_speed` / `reverse_accel` | 是否允许倒车 / 倒车速度上限（m/s，4.0 ≈ 14 km/h） / 倒车加速度（m/s²） |
| vehicle | `coast_drag` / `coast_drag_speed_coef` | 松油门后的滑行滚动阻力 / 风阻系数 |
| tuning_shop | `engines` / `brakes` / `equipped` | 发动机与刹车**模块表**（throttle_rate 油门加速度、brake_rate 刹车减速度等）+ 当前装备 ID。后续商城系统购买升级只需改写 `equipped` 即可切换动力总成 |
| levels | `goal_value` / `unit` / `meters_per_unit` / `distance_scale` | 关卡目标数值 / 单位 / 单位换算米数 / 里程显示倍率（默认 1.0；G1/G2 各 20 公里 ≈ 1.6 圈） |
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
| scoring | `enabled` | 是否启用结算评分与金币（关闭后结算层只有标题，不入账） |
| scoring | `weights.distance` / `weights.time` / `weights.clean` | 三项得分权重（里程 / 用时 / 驾驶） |
| scoring | `star_thresholds` | 1/2/3 星的总分门槛（必须三个非负且不递减，否则整段回退默认 `[0.0, 0.6, 0.85]`） |
| scoring | `par_avg_speed_mps` / `clean_scrape_budget` | 用时分满分对应的平均车速（m/s）/ 驾驶分归零对应的刮蹭次数 |
| scoring | `clean_collision_budget` | 驾驶分归零对应的撞车次数（与刮蹭预算各自独立扣减） |
| traffic | `enabled` / `density_per_km` | 交通车辆总开关 / 每公里车辆数（按生成窗口长度折算成目标辆数） |
| traffic | `spawn_ahead_m` / `despawn_behind_m` | 生成窗口：前方多远（米）的雾中补车 / 落到身后多远即回收。车只在窗口远端 85%~100% 处生成，保证由远及近进入视野 |
| traffic | `min_gap_m` / `spawn_attempts` | 同车道最小车距（米，跟车让行与生成间距都用它）/ 每帧最多尝试生成几次 |
| traffic | `speed_range_mps` / `oncoming_ratio` | 车速范围 [最小, 最大]（m/s）/ 新生成车辆落在对向车道的概率 |
| traffic | `model_replace_ratio` | 新车使用带 `model` 路径车型的概率（0=全占位，1=全导入模型；某一类车型为空时自动回退到另一类） |
| traffic | `vehicle_types` | 车型表：`id` / `length` / `width` / `height` / `mass` / `color` / `model`（`model` 为空用占位几何体，填路径则加载外部模型并按 `length` 缩放贴地；`mass` 用于动量守恒，已导入警车与压路机两个 glTF） |
| traffic | `collision.player_length` / `player_half_width` | 玩家车辆的碰撞矩形尺寸（米） |
| traffic | `collision.player_mass` / `restitution` | 玩家车质量（kg）/ 恢复系数（0=碰后同速，1=完全弹性）；与车型 `mass` 一起按一维动量守恒算双方碰后速度 |
| traffic | `collision.cooldown_s` | 两次碰撞计数之间的最短间隔（秒）；同一次接触只记一次 |
| traffic | `follow.min_gap_m` / `follow.time_headway_s` | 跟车最小车距（米）/ 车头时距（秒）：IDM 跟车模型的安全距离参数，越大车流越保守 |
| traffic | `follow.max_accel` / `follow.comfort_decel` / `follow.emergency_decel` | 跟车加速度上限（m/s²）/ 舒适减速度（m/s²）/ 紧急制动上限（m/s²，真实乘用车约 8） |
| traffic | `follow.avoid_trigger_gap_m` / `follow.avoid_speed_margin` | 触发变道绕行的车距阈值（米）/ 前车比本车慢多少才值得绕（m/s） |
| traffic | `follow.lane_change_clear_m` / `follow.lane_change_cooldown_s` | 变道目标车道要求的净空（米）/ 两次变道之间的冷却（秒），防止反复横跳 |
| traffic | `impact.brake_decel` | 被撞后失控状态的急刹强度（m/s²），越大掉速越快 |
| traffic | `impact.scatter_mps` | 被撞时车身被撞偏的横向甩出速度（m/s），真实碰撞总带一点横向扰动 |
| traffic | `impact.scrape_friction` | 侧刮时的纵向摩擦掉速系数（乘以车速），远小于正面碰撞 |
| scoring | `reward.per_km` / `reward.per_viewpoint` / `reward.star_bonus` | 每公里金币 / 每个新收录观景点金币 / 1~3 星额外金币 |
| debug | `enabled` | 是否输出调试日志 |
| audio | `enabled` / `master_volume` | 音效总开关 / 主音量兜底值（游戏设置页的滑条优先，存于 `user://settings.json`） |
| audio | `sfx_volume` / `ambient_volume` / `ui_volume` | 音效 / 环境音 / UI 音量（0~1，各自独立总线） |
| audio | `engine_volume` / `engine_pitch_min` / `engine_pitch_max` | 引擎声音量 / 音调随转速变化的上下限 |
| audio | `engine_rpm_to_layer` / `engine_idle_volume` | 转速映射到分层位置的比例（0~1）/ 怠速基础音量（停车不熄火，仍有怠速声） |
| audio | `engine_load_volume_gain` / `engine_load_pitch_gain` | 油门负载对音量 / 音高的加成上限（负载越高越响、越亮） |
| audio | `engine_shift_pitch_drop` | 换挡瞬间的音高额外下压（模拟收油断扭矩） |
| audio | `gearbox.gear_count` / `gearbox.gear_ratios` | 档位数 / 各档转速倍率（索引 0 = 最高速档，倍率 1.0；倍率越大扭矩越强） |
| audio | `gearbox.idle_rpm` / `gearbox.redline_rpm` | 怠速转速 / 断油转速（rpm），决定转速归一化的两端 |
| audio | `gearbox.shift_down_ratio` / `gearbox.base_speed` | 降挡阈值（占断油转速比例）/ 极速（m/s，与 `vehicle.base_speed` 一致） |
| audio | `engine_lowpass_hz` / `engine_eq_db` | 引擎专用总线的低通截止频率 / 六段均衡增益（32/100/320/1k/3.2k/10k Hz，dB），用于压高频"哒哒"感、抬低频 |
| touch | `enabled` / `button_scale` / `opacity` | 触屏控件总开关 / 按钮整体缩放 / 未按下时的透明度 |
| touch | `steer_strength` / `pedal_strength` | 虚拟转向键与踏板按到底时的输入强度（0.1~1.0） |

音效素材全部为 **CC0**，来源与逐条授权记录见 `assets/audio/LICENSES.md`；
`scripts/AudioManager.gd` 为 autoload 单例（UI 点击音在 `MenuUI.style_button` 一处统一挂接，
护栏撞击音监听 `state_changed`，环境音风/雨监听 `surface_changed` 与场景切换）。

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
  ViewpointTracker.gd     观景点打卡状态机：进圈 / 停稳 / 收录 / 存档（纯逻辑，无 UI）
  ViewpointHUD.gd         观景点 HUD：底部提示 / 收录卡片 / 右上进度
  FuelSystem.gd           燃油状态机：消耗 / 服务区加油 / 低油与耗尽（纯逻辑，无 UI）
  FuelHUD.gd              燃油 HUD：右下油量条 / 服务区提示
  VehicleDamage.gd        车损状态机：刮蹭时按车速扣健康度 / 归零结算（纯逻辑，无 UI）
  DamageHUD.gd            车损 HUD：右下车辆健康条（无尽公路）
  FacilityGuide.gd        车机屏导航：下一个服务区 / 未收录观景点的沿路距离（纯计算）
  gameplay/               结算层（逻辑与表现分离）
    RunStats.gd           本局采集器：里程 / 用时 / 刮蹭 / 撞车 / 收录 / 耗油（纯累计，无表现）
    ScoreCalculator.gd    纯函数算分：分项得分 + 星级 + 金币（无副作用，可单独验证边界）
    RunSettlement.gd      结算协调器：接信号 → 采集 → 算分 → 入账，同一局只结算一次
    ProgressStore.gd      进度存储（autoload）：SQLite 读写最佳成绩 / 历史排名与金币余额，打不开库时降级内存
    ResultPanel.gd        结算内容构建：只把结果字典渲染成控件
  traffic/                交通车辆层
    TrafficConfig.gd      交通配置的数据源（唯一读取口，带边界保护）
    TrafficPath.gd        交通用的道路路径（纯数据：累计里程 / 里程↔位置互查 / 闭环回绕）
    TrafficPhysics.gd     交通纯计算：重叠深度 / 碰撞分类 / 动量守恒冲量 / IDM 跟车加速度（无副作用，可单独验证）
    TrafficFollower.gd    跟车与避让决策：找前车（含玩家）→ IDM 加速度 → 目标车道（纯决策，不移动车）
    TrafficModel.gd       车辆外观构建器：占位几何体，或按 `model` 路径加载外部模型（失败回退占位体）
    TrafficVehicle.gd     单辆车：里程 / 车道 / 速度 / 状态（巡航·被撞失控），被撞后自行恢复（不含判定）
    TrafficSystem.gd      交通装配器：生成窗口 / 回收 / 每帧调度 / 与玩家的矩形碰撞（发 collided 信号）
    TrafficSelfTest.gd    交通自检（--traffic-shot）：造场景 + 循迹自动驾驶 + 采样打印跟车与碰撞结论
  settings/
    DrivingSettings.gd    驾驶设置（autoload）：用户覆盖 / 按键改绑 / 持久化 / 叠加到 ConfigManager
  menu/
    DrivingSettingsPage.gd 驾驶设置页：五页签 + 恢复默认 / 重新开始 / 完成（主菜单与暂停菜单共用）
    tuning/
      TuningPanelBase.gd  调参页基类：标签 + 滑条 / 选项 / 开关行 + 数值刷新
      VehicleTuningPanel.gd   动力：油门加速度 / 最高车速 / 刹车强度 / 倒车限速
      FuelTuningPanel.gd      油耗：油耗倍率 / 油箱容量 / 加油速度 / 低油阈值
      FacilityTuningPanel.gd  设施：每段服务区数量 / 横向偏移 / 判定半径 / 观景点开关
      KeyBindingPanel.gd      按键：8 个动作改绑 + 冲突检测 + Esc 取消
      ViewTuningPanel.gd      视角：默认视角 / FOV / 追尾机位 / 环视灵敏度与缩放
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
    EngineAudio.gd        引擎声组件：四层稳态循环（怠速/低速/中速/高速）按实时转速交叉淡化，怠速常驻、负载影响音量与音色
    EngineRpm.gd          引擎转速模型（纯函数）：车速 + 油门 → 转速/档位/负载，还原"档内爬升、换挡回落"的锯齿特征
    ParkedLookController.gd 停车环视：驻车停稳后右键绕车查看，松开补间回原视角
  road/                   道路生成层
    RoadConstants.gd      道路沿线植被的外观规格（唯一数据源）
    RoadContext.gd        道路生成的共享上下文（纯数据：路基采样点 / 路宽 / 风景带 / 地形引用）
    RoadRandom.gd         确定性随机流：make_rng(stream) 派生各路独立流 + shuffle_with_rng
    RoadPart.gd           道路组件基类：build(ctx) 入口，组件之间互不持有引用
    RoadSurface.gd        路面本体：路面网格 + 边缘/中央标线 + 道路纵断面高程
    RoadArrows.gd         车道方向箭头：每条车道一枚平面箭头，对向车道反向
    RoadBridges.gd        桥梁结构：落差超阈值处生成栏杆 / 侧梁 / 桥墩
    RoadTunnels.gd        山体隧道：埋深最大的路段生成山体外壳 / 拱形管壁 / 洞口框 / 顶部灯带
    RoadVegetation.gd     路侧植被：乔木 / 灌木 / 岩石 + 草丛野花
    RoadLandmarks.gd      沿路地标：花田 / 村庄 / 湖泊 / 雪山 / 秋林 / 风车 / 石庭 / 宝塔
    RoadSigns.gd          路牌：沿路肩立的地名牌（白框 + 绿底 + 中文地名 + 立柱）
    RoadLocationNames.gd  地名数据源：从 CSV 读取地名供路牌使用
    RoadViewpoints.gd     观景点：按风景段路侧选点 + 观景台几何（纯数据交给 ViewpointTracker）
    RoadServices.gd       服务区：按风景段另一侧选点 + 雨棚油泵几何（纯数据交给 FuelSystem）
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

另含主菜单 5 张截图（`menu_home` / `menu_levels` / `menu_ranking` / `menu_help` / `menu_settings`），由调试参数自动生成：`Godot_..._win64.exe --path <项目> -- --menu-shot`。

另有挡风玻璃 AR 抬头提示 3 张截图：`ar_accel_light`（轻点油门，进度条约 1/3）、`ar_accel_full`（地板油，接近满条）、`ar_decel`（刹车减速，琥珀色），由调试参数自动生成：`Godot_..._win64.exe --path <项目> -- --ar-shot`。

车外环绕检查图 5 张（`ext_01_front34` ~ `ext_05_cabin`），用于验证"整台车是否紧凑完整、有没有拼装感"，
由调试参数自动生成：`Godot_..._win64.exe --path <项目> -- --exterior-shot`。

触屏控件自检 4 张截图（`touch_01_pressed` ~ `touch_04_look`），由调试参数自动生成：
`Godot_..._win64_console.exe --path <项目> --fixed-fps 60 -- --touch-controls --touch-shot`。

## 启动验证

在仓库根目录执行：

```powershell
./tools/run_game.ps1 -Project HighwayDrive
```

## 多平台导出

`tools/build_game.ps1` 会先导入资源、跑一次主场景校验，再按平台导出：

```powershell
./tools/build_game.ps1 -Project HighwayDrive                            # Windows
./tools/build_game.ps1 -Project HighwayDrive -Platform Linux            # Linux x86_64
./tools/build_game.ps1 -Project HighwayDrive -Platform Android -Configuration debug
./tools/build_game.ps1 -Project HighwayDrive -Platform All              # 三平台
```

产物都在 `build/HighwayDrive/`：

| 平台 | 预设 | 产物 |
| --- | --- | --- |
| Windows | `Windows Desktop` | `HighwayDrive.exe` + `HighwayDrive.pck` |
| Linux | `Linux/X11` | `HighwayDrive.x86_64` + `HighwayDrive.pck`（pck 必须与可执行文件同目录） |
| Android | `Android` | `HighwayDrive.apk`；`-Configuration debug` 为 `HighwayDrive-debug.apk` |

前置条件与约定：

- 导出模板位于 `%APPDATA%/Godot/export_templates/4.2.2.stable/`。缺少时可用
  `node tools/fetch_export_template.mjs <模板目录> templates/linux_release.x86_64 templates/android_release.apk ...`
  只拉需要的成员（Android 模板较大，release 约 81 MB、debug 约 96 MB）。
- Android 需要先在编辑器设置里配置 Android SDK、Java SDK 与 debug keystore。本机已配置
  JDK 21 + SDK 36/37 + `~/.android/debug.keystore`；Android 预设要求项目开启
  `rendering/textures/vram_compression/import_etc2_astc=true`（已开启）。
- Android 发行包必须签名。未传 `-AndroidKeystore` 时脚本会退回本机 `debug.keystore`
  （可侧载测试，**不能上架**）；正式发布请显式传入自己的 release keystore：
  `-AndroidKeystore <path> -AndroidKeystoreUser <alias> -AndroidKeystorePassword <pass>`。
- 应用图标由 `tools/make_icons.ps1` 生成：`assets/icons/icon_512.png`（桌面/项目图标）、
  `icon_192.png`（传统启动图标）、`icon_fg_432.png` / `icon_bg_432.png`（自适应前景/背景）。
- Android 预设包名为 `com.highwaydrive.game`、versionCode 3 / versionName 0.6.0；
  上架前需改成自己的唯一包名并递增版本。
- 密钥库**不写进** `export_presets.cfg`：构建时通过环境变量
  `GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD` 注入（`tools/build_game.ps1`
  的 `-AndroidKeystore*` 参数即按此设置），避免密码进入仓库。

## GitHub Actions 自动发布

`.github/workflows/build-release.yml`：推送 `vX.Y.Z` 标签时自动完成

1. 安装 Godot 4.2.2 与导出模板、JDK 17、Android SDK；
2. 导出 Windows 包（zip）与签名的 arm64 APK；
3. 以标签名发布 GitHub Release 并上传两个产物（`workflow_dispatch` 手动触发只产构件）。

首次使用需在仓库配置三个 Actions secrets（密钥库私钥不要提交进仓库）：

```bash
base64 -w0 release.keystore > keystore.b64
gh secret set ANDROID_KEYSTORE_BASE64   --repo <owner>/HighwayDrive < keystore.b64
gh secret set ANDROID_KEYSTORE_USER     --repo <owner>/HighwayDrive --body "<alias>"
gh secret set ANDROID_KEYSTORE_PASSWORD --repo <owner>/HighwayDrive --body "<password>"
```

未配置密钥库 secret 时，工作流只构建 Windows 包并跳过 Android。

> Android 触屏驾驶控件已接入：左下转向、右下油门/刹车、右侧暂停/视角/拍照/手刹；
> 驻车停稳后可在画面中上部单指拖动环视、双指捏合缩放；系统返回键逐级返回。
> 桌面调试用 `--touch-controls` 强制显示，`--touch-shot` 可跑一次两指自检并截图。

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

### 交通车辆自检（`--traffic-shot`）

交通行为（跟车 / 避让 / 碰撞 / 被撞恢复）需要看**速度序列**才能判定，
因此单独提供一个自检入口，由 `scripts/traffic/TrafficSelfTest.gd` 造场景并打印结论：

```powershell
./engine/godot-4.2.2-stable/Godot_v4.2.2-stable_win64_console.exe --fixed-fps 60 --resolution 1280x720 --path projects/HighwayDrive -- --auto-start 0 --traffic-shot
```

> ⚠️ **不要加 `--headless`**：自检要截图，而 `RenderingServer.frame_post_draw`
> 在无头模式下不会触发，进程会一直挂在等待处（表现为"跑很久没输出"）。
> 需要窗口模式才能正常结束（约 40~60 秒后自行退出）。

自检内置**循迹自动驾驶**（按航向误差 + 横向误差打方向）：弯道上不打方向必然驶离车道，
不这样做就撞不上测试车、验不出结论。输出的关键行：

| 打印键 | 判据 |
| --- | --- |
| `TRAFFIC_MOMENTUM` | 碰撞前后总动量相等（`delta` 应为 0） |
| `TRAFFIC_HITCLASS` | 追尾判纵向（`long=1`）、侧刮判横向（`side=2`） |
| `TRAFFIC_IDM` | 跟车加速度：车距近为负（减速）、车距远转正（恢复巡航） |
| `TRAFFIC_COLLISION` | 命中次数、玩家碰后被限速（不会穿过前车） |
| `TRAFFIC_BLOCKER_SERIES` | 被撞车「车速 / 间距 / 横向偏差」序列：车速应有多次变化（减速—恢复），**不应是一条水平线** |
| `TRAFFIC_RECOVER` | 被撞车恢复过程：车速应从 0 逐步回到巡航速度 |
| `TRAFFIC_FOLLOW` | 后车随前车调整车速，车距保持稳定 |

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

> 🔑 **根因不是某条具体命令，而是"共享可写目录"。**
> `--editor --import` 重建 `.godot/`；`export_loop.py` 每一轮 `rmtree(_shots)`；
> 两者都会把别的进程正在用的状态删掉或改掉。**"约定不要并发"依赖人不同时跑 —— 不可靠**，
> 所以真正的修法是**把各自的工作目录私有化**，而不是互相打招呼：

| 工具 | 私有化方式 | 隔离效果 |
| --- | --- | --- |
| `verify_cockpit.py --mode build` | 把产物复制到 `tempfile.mkdtemp(prefix="hd_verify_build_")` 再跑，跑完清理 | 与任何并发导出完全隔离 |
| `export_loop.py` | 每次运行 `mkdtemp(prefix="hd_export_stage_")` 建**唯一**私有沙箱；发布用 `publish_atomic()` 写临时文件再 `os.replace` 换名 | 两个 export_loop 实例不再互相 rmtree 对方的 stage；队友复制 `build/` 产物时不会读到写了一半的 exe |

> ⚠️ **`os.replace` 在 Windows 上要求目标文件带 DELETE 共享。**
> 若目标正被别的进程打开（对方正在读 `build/` 里的产物），换名会失败，
> 此时 `publish_atomic()` 退回普通覆盖（原子性降级为"可能被读到半张"，但不至于让整轮导出失败）。

### 字节级基线（md5 清单，可入库）

固定帧步长下的判据本就是"逐字节一致"，所以**基线不需要存 PNG，存 md5 清单就够**：

> **前提：md5 清单能当判据，靠的是 `--fixed-fps 60` 把判据收紧到"逐字节一致"。**
> PNG 的 570 KB 二进制与它的 md5 **完全等价**，前提是判据就是逐字节一致——
> 这正是固定帧步长带来的。若不固定帧步长，判据退化为"≤ 噪声底"，
> 那时 PNG 才还有额外价值（能算差异像素分布、能定位是哪块区域变了）。
> 现在判据收紧后，PNG 的视觉信息被完全丢弃 → 只剩 md5 → **换清单零信息损失**。
> 所以别再想"要不要把 PNG 也存一份便于目视"，也别怀疑"清单这么小是不是不够严谨"。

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

**`refresh` 现在有内建的源码守卫，不必再靠"人工等 20 秒"**：
- **源码指纹（路径 + 内容）写进清单**：`code_sha256 = <哈希>`。算法是"每一项先更新相对路径，
  再更新文件字节"——**只哈希内容会漏掉"新增了文件"这种情况**，路径参与哈希才能认出来。
- **静止守卫**：`refresh` 先等源码静止（连续一段时间指纹不变），源码还在改就**直接拒绝刷新**
  （`[FAIL] 源码在这 N 秒里还在变动，拒绝刷新基线`）；截图跑完**再取一次指纹**，
  截图期间源码被改同样拒绝写入——半成品状态的基线几分钟后就会失效。
- **`check` 能自证基线对应哪一份代码**：源码指纹一致报 `[OK] 源码指纹一致：画面没变，代码也没变`；
  源码变了但截图仍逐字节相同时报 `[WARN] 源码指纹已变` 并说明"这次改动不影响车外画面"。

**`refresh` / `check` 都带整车存在性检查**：md5 判据只能证明"两次跑出来的画面一样",
**证明不了"画面里有车"**——若 `scripts/car/` 被误删导致整车没生成，两次跑出来的都是空场景，
md5 照样一致，会给出**假绿灯**。所以工具在比对前先查车漆像素占比（阈值 2%，与
`verify_cockpit.py` 的 exterior 检查同一套口径），不达标直接 FAIL，**拒绝把空场景写进基线**。

> ⚠️ **源码指纹必须按二进制读磁盘字节，且写回时也必须用二进制。**
> 两个方向都会悄悄丢信号：
> - **读**：用文本模式算哈希会因 Python 的 universal newlines 把 LF / CRLF 差异**静默吞掉**，
>   哈希不变 → 稳定性判定失效 → 可能导出一份"行尾已变"的源码快照。
> - **写**：用文本模式写文件会把行尾从 LF 转成 CRLF，而 `git diff` 在 `core.autocrlf` 下**看不出差异**，
>   磁盘字节却变了（实测一次改写引入了 65 个 CRLF）——这会**污染源码指纹**这类判据。
> - git blob 哈希同样不可用：它会把行尾规范化，等于丢掉这个信号。
>
> 正确做法：`open(path, "rb")` 读字节算哈希；改文件用 `write_bytes()` 写回。
> 改完请用 `git show HEAD:<路径>` 按**字节**核对（不是看 `git diff`）。

### 确定性回归：结构化快照比对（重构类改动的**主判据**）

`tools/compare_shots.py` 的像素比对只能给出"平均差多少"，且受 MSAA / SubViewport 时序与物理帧数抖动影响，
无法回答"**是哪一处**变了"。重构类改动应改用结构化快照比对：

> `compare_shots.py` 是**底层像素差工具**，除了平均绝对差还会在比对前做**整车存在性检查**
> （车漆像素占比 < 2% 即报 `[FAIL] 整车未渲染出来` 并返回非 0；`--car-check auto|all|off`，
> 默认 auto = 只查 `ext_*` 车外图）。目前它作为 `tools/ab_exterior.py` 的内部比对环节被调用。
> **四个像素比对工具的车漆口径现已统一**（阈值 2%、算法与 `verify_cockpit.verify_exterior()` 相同）：
> `ab_exterior.py` / `ext_baseline.py` / `verify_cockpit.py` / `compare_shots.py`。

```bash
python tools/check_scene_determinism.py                          # 同项目跑 2 次并比对
python tools/check_scene_determinism.py --runs 3                 # 跑 3 次，全部两两比对
python tools/check_scene_determinism.py --baseline <OLD目录> --project <NEW目录>   # 跨版本比对
```

> ⚠️ **跨版本比对（`--baseline`）：比对器曾有传参缺陷，现已修复并验证可用——但先确认你拿到的是修复版。**
> 历史版本（`ccd1ab4`）把**函数对象**当布尔值传给子树筛选器，导致两边都筛出空集，
> 于是**改一个地形顶点哈希也判 PASS**——是**恒 PASS 的假绿灯**，比误报危险得多。
> 已在 `09eb9ca` 修复（传参改为 `False` / `True`，并加入"两棵子树都空 → 硬失败"的守卫）。
> **自检判据**：跑一次 `--baseline`，输出里必须出现
> `节点数 A=510 B=510（原始节点 A=510 B=510）`；**若显示 `节点数 A=0 B=0` 就是旧版，别信它的 PASS**。
>
> **跨版本判失败时，先看是不是有并发中的车体改动**：本轮实测（OLD 单体地形版 vs NEW 组件化版）
> 非车辆子树 PASS，但车辆子树报出 4 项差异——那是当时正在改方向盘辐条材质（`WheelSpoke` / `WheelHub`），
> **是真实漂移，不是误报**。
> **纯 CPU 结构指纹**（`ROAD_SIG` / `TERRAIN_SIG`）+ 定点采样不依赖 `tools/`，可作为交叉验证，见下文。

> **结构归一化（修复后仍需要）**：
> 组件化必然多出容器节点（如 `TerrainMeshBuilder` / `TerrainWaterBuilder`），
> 导致 Godot instance id 整体偏移 1，路径字符串随之变化——
> 若直接按原始路径比对，`RoadSigns/@Node3D@154` 与 `@155` 会被判成差异。
> 工具现在做**两级归一化**：① 实例号归一化（`@154` → `@#`），归一化后同一路径下的多个节点
> 按**内容多重集**比较（数量变化也算差异）；② 末段名等价匹配（归一化后仍只在一侧存在的路径，
> 按末段节点名配对）。
> 归一化后实测：地形网格 `v=90601/1590400048 n=90601/2243385214 i=540000/262967486` 逐字段一致 ✅，
> 水面 `v=1684/2882746590 i=2526/3293441220` 一致 ✅。

| 文件 | 作用 |
| --- | --- |
| `tools/dump_scene_state.gd` | 快照场景树：每个 Node3D 的 global_transform、网格顶点 / 索引哈希、材质关键属性、MultiMesh 实例变换 |
| `tools/compare_scene_state.py` | 比对两份快照，定位差异节点 |
| `tools/check_scene_determinism.py` | 一条命令跑完「快照 N 次 + 两两比对」；**自动把项目复制到仓库外的临时目录再跑**，避免并发编辑污染 |
| `tools/test_compare_scene_state.py` | **比对器自身的合成回归用例**（11 条，秒级完成，不需要跑 Godot）——防"假绿灯"复发专用 |

> **改动判据工具后，先跑一次合成回归**：
> ```bash
> python tools/test_compare_scene_state.py
> ```
> **为什么必须单独测判据**：比对器曾把"要比哪棵子树"的布尔误传成函数，导致它对任意差异都判 PASS。
> 而"同项目跑两次"**永远 PASS**，测不出判据是否还有检测能力——**只有"两份不同的快照"才能暴露**。
> 这 11 条用例覆盖：完全相同 / 实例号偏移 / 组件化插入容器 / 顶点哈希改一位 /
> **「同路径内容不同」与「同名内容不同」的区分** / strict 模式 / 整车没生成 /
> pitch 抖动在容差内 / pitch 真实漂移超容差。
> 实测 11/11 通过（秒级）。

**判定规则**（`check_scene_determinism.py` 的 docstring 里也写了）：
- **非车辆子树**（世界 / 道路 / 地形 / 景观 / 材质 / 网格）→ 要求**归一化后一致**
  （实例号 `@154` → `@#`；末段名等价匹配），这是重构正确性的主判据。
  归一化是必须的：组件化重构会插入容器节点、Godot 实例号整体偏移，两者都会让路径字符串变掉，
  **但都不是行为漂移**——不做归一化，跨版本比对必然误报。
- **车辆子树** → pitch 用容差 `Δ ≤ 1e-6 rad` 判定。**这个容差是给「车辆行为真实漂移」留的闸，不是用来吸收运行间抖动的**：
  本工具在「世界生成完成那一帧」取快照，物理帧数确定，同一份代码两次运行 Δpitch 实测为 **0**；
  而把 pitch 收敛速率从 `exp(-8.0*dt)` 改成 `exp(-6.0*dt)` 时 Δpitch = 4.07e-3 rad，工具立刻 FAIL。
- **整车没生成**（`Vehicle/CarBody` 缺失）→ **直接 FAIL**（退出码 4，不产出快照、不给假绿灯），
  这是"全绿假象"的防护。
- **两棵子树都空**（节点数 0）→ **硬失败**，不判 PASS——作用域筛选出问题时，
  "零差异"是假绿灯，必须报错而不是放行。

一条命令链上共有**三处显式硬失败**，都是"工具自己出问题时宁可报错也不给 PASS"：

| # | 触发条件 | 输出 |
| --- | --- | --- |
| 1 | 整车没生成（`CarBody` 缺失） | `[FAIL]` 整车未生成，退出码 4 |
| 2 | 任一子树节点数为 0 | `[内部错误] 判定逻辑有误，不能据此判 PASS` |
| 3 | 比对子进程无任何输出（根本没跑起来） | `[ERROR] 比对子进程无任何输出（退出码 N），无法判定` |

**这三条与"内容非空 / 整车存在"两道像素闸是同一个原则**：
**判据输出里的"零差异"必须先确认不是"什么都没比"。**

**仅一侧存在的节点分五类给出，不混在一起**：

| 类别 | 判定 | 含义 |
| --- | --- | --- |
| 结构重排 | 不判失败 | 父层级变化、数据一致（组件化插入容器节点的正常结果） |
| 空容器节点增删 | 不判失败 | 无 MESH / 材质 / 相机 / 光源载荷的容器节点 |
| 同名节点内容不同 | **判失败** | 末段名相同、两侧都有载荷，但**数据变了**（不是结构变了） |
| 真实节点增删 | **判失败** | 带载荷的真实节点增减（既配不上名、也对不上载荷时） |
| 内容不同 | **判失败** | 同一路径的节点数据变了 |

> **「同名节点内容不同」这一类是后补的**（提交 `949f21f`）。早期版本里，
> 「末段名相同但数据不一致」的节点会先落进「真实节点增删」分支——**判定结论没错（照样 FAIL）**，
> 但报告读起来像"结构变了"，而实际是"数据变了"。补了这一级配对后，报告与事实对齐。

加 `--strict-struct` 可把前两类也判失败（`check_scene_determinism.py` 已透传）。

**节点计数同时报归一化路径数与原始节点数**：
`节点数 A=270 B=270（原始节点 A=510 B=510）`。只报原始数容易被误解成"节点少了"，
所以两套都打出来，便于区分「真的少了节点」与「只是路径归一化后变短了」。

实测灵敏度：改 `terrain.height_scale` 26→30 时，像素只动 0.0063~0.0188 平均差，
而结构化快照能**直接点名是哪个节点的哪个属性变了**（此处是 `RoadSystem/TerrainSystem/TerrainMeshBuilder/TerrainMesh`）；改车漆色则检出车辆子树 53 个节点差异。

**阴性对照：工具不是「永远 PASS」**。造一个只把 `terrain.height_scale` 从 26.0 改成
26.026（**0.1%**）的副本、其余代码不动，跑跨版本比对（实测输出）：

```
非车辆子树一致（归一化后）→ FAIL
  [结构重排] 1 组（RiverWater 仍配对成功：水面由河流曲线决定，不依赖 height_scale）
  [真实节点删除] 1 组:  RoadSystem/TerrainSystem/TerrainMesh
  [真实节点新增] 1 组:  RoadSystem/TerrainSystem/TerrainMeshBuilder/TerrainMesh
[FAIL] 非车辆子树存在真实差异 —— 这属于真实的行为漂移，必须解释。
```

即地形网格的顶点 / 法线哈希一变，结构重排配对就失败 → FAIL；
**水面不受影响仍能正确配对**，说明判别是**按数据敏感度**的，不是粗粒度全盘 FAIL。
**双向证明成立：真等价 → PASS，真回归（哪怕 0.1%）→ FAIL 且点名到具体节点。**

> ⚠️ **上面这段输出的措辞要照实读**：它点名的是「真实节点删除 / 真实节点新增」，
> 而**实际发生的是"同名节点的数据变了"**——顶点哈希一变，末段名配对时内容不相等，
> 于是落到了增删分支。**判定结论完全正确（FAIL + 点名 `TerrainMesh`）**，只是报告读起来像"结构变了"。
> 工具已补上「同名节点内容不同」这一级配对（提交 `949f21f`），现在同一场景的输出是：
>
> ```
> 节点数 A=5 B=7（原始节点 A=5 B=7）| 仅 A 有=2 | 仅 B 有=4 | 内容不同=0
>    [结构重排] 父层级变化、数据一致 → 不判失败（1 组）:
>       RoadSystem/TerrainSystem/RiverWater  ≡  RoadSystem/TerrainSystem/TerrainWaterBuilder/RiverWater
>    [同名节点内容不同] 同末段名、两侧都有载荷，但数据不一致 → 数据变了（判失败，1 组）:
>       RoadSystem/TerrainSystem/TerrainMesh  ≠  RoadSystem/TerrainSystem/TerrainMeshBuilder/TerrainMesh
>    [空容器增删] 无 MESH/材质/相机/光源载荷 → 不判失败（+2 / -0）:
>       RoadSystem/TerrainSystem/TerrainMeshBuilder
>       RoadSystem/TerrainSystem/TerrainWaterBuilder
> [FAIL] 非车辆子树存在真实差异 —— 这属于真实的行为漂移，必须解释。
> ...
> === 判定: FAIL ===
> 失败原因: 非车辆子树漂移
> ```

**车辆侧归属对照**（证明"车辆侧差异只落在车辆子树段，不会混进「非车辆子树漂移」"）：
只把 `Vehicle/CarBody/DoorTrim/DoorSillFlange` 的顶点哈希改一位，其余不动 ——

```
  [PASS] 非车辆子树一致（归一化后）
  节点数 A=304 B=304 | 内容不同=1 → [内容不同] Vehicle/CarBody/DoorTrim/DoorSillFlange
  === 判定: FAIL ===  失败原因: 车辆子树漂移
```

即**车辆侧的改动被精确隔离在车辆子树段**：非车辆子树照常 PASS，不会被牵连误报。

**修复前后的对照实测**（用两份只差**一个地形顶点哈希**、其余 510 节点逐字节相同的快照）：

| 比对器版本 | 输出 | 判定 |
| --- | --- | --- |
| 旧版（`ccd1ab4`） | `节点数 A=0 B=0 \| 内容不同=0` | **PASS ← 假绿灯** |
| 修复版（`09eb9ca` 起） | `节点数 A=510 B=510（原始节点 A=510 B=510）\| 内容不同=1`，并点名 `World/Node0` | **FAIL ← 正确** |

这条对照是"假绿灯"最直接的证据：**旧版连改了地形顶点都察觉不到**。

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

**实测强度**：仓库外副本，每变体连跑 **6 对**外环绕截图（`--exterior-shot` 出 5 张 `ext_*.png`），
共 **30 次比对全部 0 差异像素**——且 **MSAA 4x 与 FXAA 全部开着**
（`project.godot:74` `msaa_3d=2`、`:75` `screen_space_aa=1`）。
即 `--fixed-fps 60` 是**唯一**需要加的参数，不需要关任何抗锯齿。

（不带 `--fixed-fps` 时并非 0：物理帧长随机器负载抖动 → 车辆俯仰角指数平滑器按物理帧收敛
→ Δpitch ≈ 4e-7 rad → 车体整体微移约 **0.4 微米** → 被 MSAA(4x) 放大成边缘亚像素抖动，
噪声底约 **0.0037~0.0054 平均差 / 277~686 差异像素**，且随机器负载浮动。
`--fixed-fps` 默认 0 = 原有行为不变，但**验收必须显式加 60**，否则判据会随机器负载漂。）

**不固定帧步长时，噪声具体长什么样**（读数用来看图，别拿它当判据）：
- **差异是 ±1 的 LSB 抖动，不是几何位移**：差异像素的颜色对几乎全是 ±1，
  例如 `(133,27,26) → (134,27,26)`、`(199,85,85) → (199,86,85)`；唯一较大的跳变只有 3 像素。
  0.4 μm 位移 ÷ 约 1 cm 的像素足迹 ≈ 4e-5 覆盖率变化 → 8bit 量化正好 ±1。
- **"大片区域"是包围盒不是填充**：`ext_01` 差异只有 **370/921600 = 0.04%**，
  **323 个连通块里 296 个是单像素（91.6%）**，最大块 10 px。
- **差异集中在红色车漆的轮廓边缘**：红色系（`133,27,26` / `199,85,85` / `201,89,88` / `167,60,59`）
  占差异像素绝大多数。车漆色字面量 `Color(0.62, 0.11, 0.10)` 全工程唯一一处在
  `scripts/car/CarPart.gd:43`（`paint_material()`），可据此定位。

> ⚠️ **不要靠关抗锯齿来归零。** 实测 `msaa_3d=0` 后噪声**并不归零**
> （`ext_02` 仍稳定 162~256、`ext_03` 稳定 120、`ext_04` 稳定 54 差异像素）——
> 因为根因是**物理帧数依赖**，不是 AA 采样顺序。关 AA 只是换了个噪声量级，问题还在。
> 要归零只有一条路：**加 `--fixed-fps 60`**。

据此：
- **判据：加 `--fixed-fps 60` 后要求 0.00**（逐字节一致 / md5 相同；实测 6 对 × 5 张共 30 次全 0）。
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

