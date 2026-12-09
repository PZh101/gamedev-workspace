extends Node3D
## 座舱配件装配器 + 双视角相机架宿主。
##
## ## 建模思路（重要）：**先造一台完整、紧凑的汽车（CarBody），再把相机放到驾驶位**。
## 车身、座舱、仪表台、仪表组、方向盘、后视镜全部按同一套车身坐标摆布，
## 彼此严丝合缝；相机像真人一样从座位上看出去，所以不会再有"一堆零件拼装"的感觉。
## 左舵：驾驶员眼点在车身左侧（x 为负），仪表台整体向副驾侧（右）展开。
##
## ## 本文件只做两件事
## 1. **装配**：把相机架（VehicleCameraRig：驾驶舱/追尾双视角）与
##    整车（CarBody）、四个座舱组件按顺序装到车辆根节点上；
## 2. **转发**：把 Main.gd 连过来的信号转给对应组件。
##
## 相机的机位、视角切换、cull_mask 全部在 VehicleCameraRig 里；
## 具体的建模代码都在 `scripts/cockpit/` 下按职责拆开了：
##   CockpitDimensions  座舱配件尺寸的唯一数据源
##   CockpitConfig      config 读取与类型转换
##   CockpitPart        组件基类
##   VehicleCameraRig   双视角相机架（C 键切换驾驶舱/追尾全景）
##   InstrumentCluster  仪表组（指针表盘 + 数字屏）
##   SteeringWheel      方向盘 + 转向柱
##   ArHud              挡风玻璃 AR 抬头提示
##   MirrorRig          后视镜组（含降频渲染）
##
## 这样"改仪表大小"只动 CockpitDimensions，"改 AR 触发阈值"只动 config，
## 而不必在一个近千行文件里翻找——这正是之前难以调整的根因。

var _vehicle: Node3D
var _cockpit_scale: float = 1.0
var _rig: VehicleCameraRig

# 座舱组件
var _cluster: InstrumentCluster
var _steering: SteeringWheel
var _ar_hud: ArHud
var _mirrors: MirrorRig
var _engine_audio: EngineAudio
## 中控屏由 CarBody 装配（它在车体坐标系里），这里只持引用做文字转发。
var _center_stack: CarCenterStack
# 屏幕文案缓存：Main 可能在 _build_cockpit 之前就推来第一条天气，
# 先存起来，装配完成后统一刷一次，避免首屏停在占位文案上。
var _screen_primary := ""
var _screen_secondary := ""

func _ready() -> void:
	_vehicle = get_parent() as Node3D
	_cockpit_scale = float(ConfigManager.get_value("cockpit", "scale", 1.0))

	# 场景里本节点带旧相机机位偏移（position 0,0.25,0）——旧版由脚本用眼点
	# 覆盖掉；现在相机由 rig 按眼点摆放，这里必须清零本地偏移，
	# 否则两台相机整体被抬高 25cm。旋转（-0.03 俯仰）保留，由 rig 继承。
	position = Vector3.ZERO

	# 相机架：两台相机（驾驶舱 / 追尾全景），默认进驾驶舱视角。
	# 相机作为本节点子节点，自动继承车辆的位移、转向与俯仰。
	_rig = VehicleCameraRig.new()
	_rig.name = "VehicleCameraRig"
	add_child(_rig)

	# 整车 + 座舱配件：注意此刻正在父节点（车辆）的子节点 setup 过程中，
	# 此时给父节点 add_child 会被引擎拒绝（"Parent node is busy setting up children"），
	# 必须延迟一帧。
	call_deferred("_build_cockpit")

## 当前是否为追尾全景视角（外部查询用）
func is_chase_view() -> bool:
	return _rig != null and _rig.is_chase_view()

## 引擎声组件（供引擎声自检读取各层音量）
func get_engine_audio() -> EngineAudio:
	return _engine_audio

## 构建整台车 + 座舱内配件：车身 → 仪表组 → 方向盘 → AR 提示 → 后视镜
func _build_cockpit() -> void:
	var body := CarBody.new()
	body.name = "CarBody"
	body.scale = Vector3.ONE * _cockpit_scale
	_vehicle.add_child(body)
	body.build(_cockpit_scale)

	_center_stack = body.get_node_or_null("CenterStack") as CarCenterStack
	_apply_screen_text()

	_cluster = _attach(InstrumentCluster.new(), "InstrumentCluster") as InstrumentCluster
	_steering = _attach(SteeringWheel.new(), "SteeringWheel") as SteeringWheel
	_ar_hud = _attach(ArHud.new(), "ArHud") as ArHud
	_mirrors = _attach(MirrorRig.new(), "MirrorRig") as MirrorRig
	_mirrors.set_update_interval(
		CockpitConfig.integer("camera", "mirror_update_interval", 3)
	)
	_engine_audio = _attach(EngineAudio.new(), "EngineAudio") as EngineAudio

## 挂一个座舱组件到车辆根节点并完成装配。
## 组件自己创建子网格，不碰父节点——避免 "Parent node is busy setting up children"。
func _attach(part: CockpitPart, node_name: String) -> CockpitPart:
	part.name = node_name
	_vehicle.add_child(part)
	part.build(_vehicle)
	return part

# 各组件自驱动（ArHud 淡入淡出、MirrorRig 相机同步），
# 本文件不参与，避免同一状态被两处驱动导致不同步。

# ---------------------------------------------------------------- 对外接口
## Main.gd 只认这五个方法，内部怎么分发由组件自己决定。
func set_steer_visual(steer_angle: float) -> void:
	if _steering != null:
		_steering.set_steer_angle(steer_angle)
	if _cluster != null:
		_cluster.set_steer(steer_angle)

func set_speed_reading(speed: float) -> void:
	if _cluster != null:
		_cluster.set_speed(speed)
	if _engine_audio != null:
		_engine_audio.set_speed_reading(speed)

## 油门开度（0~1）：转发给引擎声组件，用于表现负载与音色亮度
func set_throttle_reading(throttle: float) -> void:
	if _engine_audio != null:
		_engine_audio.set_throttle_reading(throttle)

func set_odometer_reading(distance: float) -> void:
	if _cluster != null:
		_cluster.set_odometer(distance)

func set_vehicle_state(state: int) -> void:
	if _cluster != null:
		_cluster.set_vehicle_state(state)

## 接收逻辑层的纵向加速度（m/s²，正=加速、负=减速）。
## 这里只做转发，平滑与阈值判断在 ArHud 内完成。
func set_accel_reading(accel: float) -> void:
	if _ar_hud != null:
		_ar_hud.set_accel(accel)

## 车机屏两行文案（主行 / 副行，目前是下一服务区 / 下一未收录观景点的距离）。
## 空串表示该行保持原样；装配尚未完成时只缓存，装配后再补刷。
func set_screen_text(primary: String, secondary: String) -> void:
	_screen_primary = primary
	_screen_secondary = secondary
	_apply_screen_text()

func _apply_screen_text() -> void:
	if _center_stack != null:
		_center_stack.set_screen_text(_screen_primary, _screen_secondary)

