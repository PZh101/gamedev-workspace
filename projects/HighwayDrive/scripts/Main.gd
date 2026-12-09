extends Node3D

@onready var _road: Node3D = $RoadSystem
@onready var _vehicle: Node3D = $Vehicle
@onready var _hud: CanvasLayer = $HUD
@onready var _cockpit: Camera3D = $Vehicle/CockpitCamera

var _progress_label: Label
var _scenery_label: Label
var _last_scenery := ""
var _pause_layer: CanvasLayer
var _win_layer: CanvasLayer
var _settings_layer: CanvasLayer
# 玩法机制：逻辑层（纯状态机）+ HUD 表现层，二者分离挂载
var _viewpoint_tracker: ViewpointTracker
var _viewpoint_hud: ViewpointHUD
var _fuel: FuelSystem
var _fuel_hud: FuelHUD
var _damage: VehicleDamage
var _damage_hud: DamageHUD
var _facility_guide: FacilityGuide
var _touch_controls: TouchControls
# 交通车辆：生成 / 回收 / 与玩家的矩形碰撞（只减速 + 扣驾驶分，不扣健康度）
var _traffic: TrafficSystem
# 结算：采集 + 算分 + 入账的协调器（UI 由 ResultPanel 依据结果字典渲染）
var _settlement: RunSettlement

func _enter_tree() -> void:
	# 先回到基础配置，再按「关卡覆盖 < 用户设置」的顺序叠加；
	# 必须在子节点读取配置（_ready）之前生效
	ConfigManager.reload()
	LevelManager.apply_to(ConfigManager)
	DrivingSettings.apply_to(ConfigManager)
	# 比子节点更早连接，恢复默认时先刷新配置再让组件应用
	if not DrivingSettings.changed.is_connected(_on_driving_settings_changed):
		DrivingSettings.changed.connect(_on_driving_settings_changed)

func _ready() -> void:
	_setup_environment()
	_show_loading_page()
	# 等一帧让载入页先绘制出来，再分帧生成世界（协程内逐段让出主线程）
	await get_tree().process_frame
	_road.generation_progress.connect(_on_generation_progress)
	await _road.generate()
	_close_loading_page()
	_vehicle.initialize(_road)
	_wire_wheel_effects()
	_setup_gameplay()
	_setup_settlement()
	_setup_touch_controls()
	_vehicle.speed_changed.connect(_hud.on_speed_changed)
	_vehicle.parking_changed.connect(_hud.on_parking_changed)
	_vehicle.speed_changed.connect(_cockpit.set_speed_reading)
	_vehicle.acceleration_changed.connect(_cockpit.set_accel_reading)
	_vehicle.distance_changed.connect(_cockpit.set_odometer_reading)
	_vehicle.distance_changed.connect(LevelManager.update_distance)
	_vehicle.steer_changed.connect(_cockpit.set_steer_visual)
	_vehicle.state_changed.connect(_cockpit.set_vehicle_state)
	_vehicle.state_changed.connect(_on_vehicle_state_changed)
	_vehicle.surface_changed.connect(_on_surface_changed)
	# 环境音：进驾驶场景开风声（常驻低音量），返回主菜单时由 MainMenu 关闭。
	# 雨声必须显式归零：重开一局时若上一局停在湿滑路段，不重置会一直残留
	# （起始地表是干燥的，surface_changed 不会补发一次"干"）。
	AudioManager.set_ambient("wind", 0.5)
	AudioManager.set_ambient("rain", 0.0)
	LevelManager.progress_changed.connect(_on_progress_changed)
	LevelManager.level_completed.connect(_on_level_completed)
	_build_progress_label()
	_build_scenery_label()
	_vehicle.distance_changed.connect(_on_scenery_distance)
	_on_scenery_distance(0.0)
	# 调试用截图工具：-- --ar-shot 自动踩油门/刹车，分别截取加速态与减速态后退出
	if OS.get_cmdline_user_args().has("--ar-shot"):
		_capture_ar_shots()
	# 自动化验收：-- --auto-drive 按脚本跑一整圈操作并逐步截图，供脚本比对
	if OS.get_cmdline_user_args().has("--auto-drive"):
		_run_auto_drive()
	# 车身外观检查：-- --exterior-shot 从车外环绕拍若干张，用于验证"整台车"的完整性
	if OS.get_cmdline_user_args().has("--exterior-shot"):
		_capture_exterior_shots()
	# 触屏控件自检：模拟两指「右转 + 油门」与一次手刹点按，截图后退出
	if OS.get_cmdline_user_args().has("--touch-shot"):
		_run_touch_shot()
	# 交通车辆自检：-- --traffic-shot 打印车辆数量与最近一辆车的相对位置后退出
	if OS.get_cmdline_user_args().has("--traffic-shot"):
		_run_traffic_shot()

## 轮下特效装配：挂在 Vehicle 下，监听地表状态与速度信号
func _wire_wheel_effects() -> void:
	var effects := WheelEffects.new()
	effects.name = "WheelEffects"
	_vehicle.add_child(effects)
	effects.connect_vehicle(_vehicle)

# ---------------------------------------------------------------- 玩法机制

## 观景点打卡 + 燃油管理：按配置开关创建，逻辑层与 HUD 分别挂载。
## 观景点数据/服务区数据来自 RoadSystem 的纯数据列表（见 RoadViewpoints/Services）。
func _setup_gameplay() -> void:
	var level_id := "free"
	if not LevelManager.current.is_empty():
		level_id = str(LevelManager.current.get("id", "free"))
	if bool(ConfigManager.get_value("viewpoints", "enabled", true)):
		_viewpoint_tracker = ViewpointTracker.new()
		_viewpoint_tracker.name = "ViewpointTracker"
		add_child(_viewpoint_tracker)
		# 先绑定 HUD 再 setup：setup 里发出的初始进度/提示才有人接收
		_viewpoint_hud = ViewpointHUD.new()
		_hud.add_child(_viewpoint_hud)
		_viewpoint_hud.bind(_viewpoint_tracker)
		_viewpoint_tracker.setup(_road.get_viewpoints(), level_id)
	if bool(ConfigManager.get_value("fuel", "enabled", true)):
		_fuel = FuelSystem.new()
		_fuel.name = "FuelSystem"
		add_child(_fuel)
		_fuel_hud = FuelHUD.new()
		_hud.add_child(_fuel_hud)
		_fuel_hud.bind(_fuel)
		_fuel.setup(_road.get_services())
	# 车损：无尽公路专属机制（fuel 关闭、damage 开启），撞护栏掉健康度
	if bool(ConfigManager.get_value("damage", "enabled", false)):
		_damage = VehicleDamage.new()
		_damage.name = "VehicleDamage"
		add_child(_damage)
		_damage_hud = DamageHUD.new()
		_hud.add_child(_damage_hud)
		_damage_hud.bind(_damage)
		_damage.destroyed.connect(_on_vehicle_destroyed)
		_damage.setup()
	# 车机屏导航：用同一份设施数据算「下一服务区 / 下一未收录观景点」的沿路距离
	_facility_guide = FacilityGuide.new()
	_facility_guide.setup(
		_road.get_services(), _road.get_viewpoints(), _road.get_route_length())
	_vehicle.distance_changed.connect(_on_distance_for_screen)
	_on_distance_for_screen(0.0)
	# 交通车辆：道路生成完成后装配（关闭时内部直接返回，不创建车辆）
	_traffic = TrafficSystem.new()
	_traffic.name = "TrafficSystem"
	add_child(_traffic)
	_traffic.setup(_road)
	_traffic.collided.connect(_on_traffic_collided)

## 结算协调器：必须在本关的车辆 / 燃油 / 观景点都建好之后才能接信号。
## scoring.enabled=false 时不创建，结算弹层退回"只有标题"的原样。
func _setup_settlement() -> void:
	if not bool(ConfigManager.get_value("scoring", "enabled", true)):
		return
	var level_id := "free"
	var goal_meters := 0.0
	if not LevelManager.current.is_empty():
		level_id = str(LevelManager.current.get("id", "free"))
		goal_meters = float(LevelManager.current.get("goal_value", 0.0)) \
			* float(LevelManager.current.get("meters_per_unit", 1.0))
	_settlement = RunSettlement.new()
	_settlement.name = "RunSettlement"
	add_child(_settlement)
	_settlement.setup(_vehicle, _fuel, _viewpoint_tracker, level_id, goal_meters, _traffic)

## 每物理帧推进玩法逻辑；耗尽燃油时把车辆动力切到跛行模式
func _physics_process(delta: float) -> void:
	if _viewpoint_tracker == null and _fuel == null and _damage == null \
			and _traffic == null:
		return
	var pos: Vector3 = _vehicle.global_position
	# 判定「停稳」与油耗都用速度大小：倒车同样是移动，不能算停车
	var speed: float = absf(_vehicle.get_speed())
	if _viewpoint_tracker != null:
		_viewpoint_tracker.update(pos, speed)
	if _fuel != null:
		_fuel.update(delta, pos, speed, Input.get_action_strength("throttle"))
		var power_scale := 1.0
		if _fuel.is_empty():
			power_scale = float(ConfigManager.get_value("fuel", "limp_power_scale", 0.25))
		_vehicle.set_power_scale(power_scale)
	if _damage != null:
		_damage.update(delta, speed, _vehicle.is_boundary_hit())
	if _traffic != null:
		# 动量守恒要用带符号车速（倒车为负），油耗/打卡仍用上面的速度绝对值
		_traffic.update(delta, pos, _vehicle.get_speed(), _vehicle)

## 调试截图：验证驾驶舱 AR 抬头提示的三种状态（仅 --ar-shot 参数时启用）
func _capture_ar_shots() -> void:
	await get_tree().create_timer(0.6).timeout
	# 轻踩油门：刻度应只点亮两三格
	Input.action_press("throttle", 0.30)
	await get_tree().create_timer(0.8).timeout
	await _save_shot("ar_accel_light")
	# 地板油：刻度应接近满格
	Input.action_press("throttle", 1.0)
	await get_tree().create_timer(0.9).timeout
	await _save_shot("ar_accel_full")
	Input.action_release("throttle")
	# 刹车：切换为减速提示
	Input.action_press("brake", 1.0)
	await get_tree().create_timer(0.45).timeout
	await _save_shot("ar_decel")
	Input.action_release("brake")
	await get_tree().process_frame
	get_tree().quit()

## 自动化驾驶脚本：依次执行 起步 / 巡航 / 转向 / 刹车 / 驻车，每步截图后退出。
## 供 tools/verify_cockpit.py 无人值守地检查渲染与交互是否正常。
func _run_auto_drive() -> void:
	await get_tree().create_timer(0.6).timeout
	# 起步：全油门
	Input.action_press("throttle", 1.0)
	await get_tree().create_timer(2.0).timeout
	await _save_shot("auto_01_accel")
	# 巡航：松油门滑行
	Input.action_release("throttle")
	await get_tree().create_timer(1.0).timeout
	await _save_shot("auto_02_cruise")
	# 转向：方向盘应同步转动
	Input.action_press("steer_right")
	await get_tree().create_timer(0.7).timeout
	await _save_shot("auto_03_steer")
	Input.action_release("steer_right")
	# 刹车
	Input.action_press("brake", 1.0)
	await get_tree().create_timer(0.5).timeout
	await _save_shot("auto_04_brake")
	Input.action_release("brake")
	# 驻车制动
	Input.action_press("parking_brake")
	await get_tree().create_timer(0.9).timeout
	await _save_shot("auto_05_parking")
	Input.action_release("parking_brake")
	await get_tree().process_frame
	get_tree().quit()

## 交通车辆自检：跑一小段直行，打印车辆数量与最近车辆相对位置，并截一张图；
## 随后在正前方同一车道注入一辆慢车，验证命中后玩家确实减速且信号只发一次。
## 供无人值守验证"车真的生成在路上、位姿与朝向正确、碰撞链路通"。
func _run_traffic_shot() -> void:
	await get_tree().create_timer(0.6).timeout
	Input.action_press("throttle", 1.0)
	await get_tree().create_timer(2.5).timeout
	await _save_shot("traffic_01_drive")
	var count := _traffic.get_vehicle_count() if _traffic != null else -1
	var nearest := ""
	var best := INF
	var types: Array[String] = []
	if _traffic != null:
		var player_mileage: float = _traffic.get_player_mileage()
		for v in _traffic.get_vehicles():
			types.append(v.type_id)
			var rel := v.ahead_of(player_mileage)
			if absf(rel) < absf(best):
				best = rel
				nearest = "%s lateral=%.2f speed=%.1f dir=%d" % [
					v.type_id, v.lateral, v.speed, v.direction]
	print("TRAFFIC_SELFTEST count=%d types=%s nearest=%s rel=%.1f" % [
		count, ",".join(types), nearest, best])
	# 纯函数动量守恒校验：等式两边总动量相等
	var p := TrafficSystem.collide_velocities(20.0, 0.0, 1400.0, 6000.0, 0.2)
	var p_before := 1400.0 * 20.0
	var p_after := 1400.0 * float(p[0]) + 6000.0 * float(p[1])
	print("TRAFFIC_MOMENTUM before=%.1f after=%.1f delta=%.6f v1=%.3f v2=%.3f" % [
		p_before, p_after, absf(p_after - p_before), float(p[0]), float(p[1])])
	# 碰撞链路：正前方同车道 30m 放一辆静止车，持续给油 3 秒，
	# 验证命中一次、玩家被限速在前车后面（不穿过去）
	var hits := [0]
	var on_hit := func(_speed: float) -> void:
		hits[0] += 1
	_traffic.collided.connect(on_hit)
	var speed_before: float = _vehicle.get_speed()
	var blocker := _traffic.debug_spawn(30.0, _traffic.get_player_lateral(), 0.0)
	var blocker_before: float = blocker.velocity_along_player() if blocker != null else 0.0
	await get_tree().create_timer(3.0).timeout
	await _save_shot("traffic_02_collision")
	var blocker_after: float = blocker.velocity_along_player() if blocker != null else 0.0
	var block_rel: float = blocker.ahead_of(_traffic.get_player_mileage()) if blocker != null else INF
	print("TRAFFIC_COLLISION hits=%d speed_before=%.1f speed_after=%.1f blocker=%.1f→%.1f gap=%.1f" % [
		hits[0], speed_before, _vehicle.get_speed(), blocker_before, blocker_after, block_rel])
	Input.action_release("throttle")
	await get_tree().process_frame
	get_tree().quit()

func _save_shot(shot_name: String) -> void:
	var dir := ProjectSettings.globalize_path("res://_shots")
	DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [dir, shot_name])

## 车身外观检查：从车外环绕拍若干张（正面 3/4、侧面、后面 3/4、俯视），
## 用来验证"先造一台完整汽车"这件事是否真的成立——有没有断口、悬空、拼装感。
func _capture_exterior_shots() -> void:
	await get_tree().create_timer(0.8).timeout
	var cam := Camera3D.new()
	cam.name = "ExteriorInspectCam"
	cam.fov = 42.0
	cam.near = 0.05
	cam.far = 3000.0
	cam.cull_mask = 0x1 | 0x2 | 0x4
	add_child(cam)
	cam.make_current()

	var origin := _vehicle.global_position
	var shots := {
		"ext_01_front34": Vector3(4.2, 1.8, -5.2),
		"ext_02_side": Vector3(6.4, 1.0, 0.2),
		"ext_03_rear34": Vector3(-4.0, 1.9, 5.0),
		"ext_04_top": Vector3(0.4, 6.2, -0.4),
		"ext_05_cabin": Vector3(-2.2, 1.3, -2.6),
	}
	for shot_name: String in shots:
		var off: Vector3 = shots[shot_name]
		cam.global_position = origin + off
		cam.look_at(origin + Vector3(0.0, -0.05, -0.15), Vector3.UP)
		await get_tree().process_frame
		await get_tree().process_frame
		await _save_shot(shot_name)
	await get_tree().process_frame
	get_tree().quit()

## 全屏载入进度页：世界分帧生成期间每帧都会刷新（进度条 + 百分比），
## 完成后整体移除，玩家从"黑屏卡住"变成看到明确的生成进度。
var _loading_layer: CanvasLayer
var _loading_bar: ProgressBar
var _loading_pct: Label
var _loading_stage: Label

func _show_loading_page() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.name = "LoadingLayer"
	_loading_layer.layer = 100
	add_child(_loading_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(root)

	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.055, 0.085, 0.09, 1.0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	root.add_child(box)

	var title := Label.new()
	title.name = "Title"
	title.text = "正在生成沿途风景…"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	title.add_theme_constant_override("outline_size", 4)
	box.add_child(title)

	_loading_bar = ProgressBar.new()
	_loading_bar.name = "Bar"
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 1.0
	_loading_bar.value = 0.0
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size = Vector2(420, 16)
	box.add_child(_loading_bar)

	_loading_pct = Label.new()
	_loading_pct.name = "Percent"
	_loading_pct.text = "0%  准备中"
	_loading_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_pct.add_theme_font_size_override("font_size", 18)
	_loading_pct.add_theme_color_override("font_color", Color(0.82, 0.88, 0.82, 1.0))
	box.add_child(_loading_pct)

	_loading_stage = Label.new()
	_loading_stage.name = "Hint"
	_loading_stage.text = "地形、树林与沿途地标正在按里程生成，完成后自动进入"
	_loading_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_stage.add_theme_font_size_override("font_size", 15)
	_loading_stage.add_theme_color_override("font_color", Color(0.58, 0.64, 0.62, 1.0))
	box.add_child(_loading_stage)

func _on_generation_progress(ratio: float, stage: String) -> void:
	if _loading_bar != null:
		_loading_bar.value = clampf(ratio, 0.0, 1.0)
	if _loading_pct != null:
		_loading_pct.text = "%d%%  %s" % [int(round(clampf(ratio, 0.0, 1.0) * 100.0)), stage]

func _close_loading_page() -> void:
	if _loading_layer != null:
		_loading_layer.queue_free()
		_loading_layer = null
		_loading_bar = null
		_loading_pct = null
func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.53, 0.72, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.70, 0.72)
	# 远景雾：把远山与地形边缘融入天色，形成开阔的景深层次
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.82, 0.90)
	env.fog_density = 0.00055
	env.fog_sky_affect = 0.35
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.2
	add_child(sun)

# ---------------------------------------------------------------- 进度显示

func _build_progress_label() -> void:
	_progress_label = Label.new()
	_progress_label.name = "LevelProgress"
	_progress_label.anchor_left = 0.5
	_progress_label.anchor_right = 0.5
	_progress_label.offset_left = -360.0
	_progress_label.offset_right = 360.0
	_progress_label.offset_top = 20.0
	_progress_label.offset_bottom = 50.0
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_label.add_theme_font_size_override("font_size", 24)
	_progress_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	_progress_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_progress_label.add_theme_constant_override("outline_size", 3)
	if LevelManager.current.is_empty():
		_progress_label.text = "无尽公路 · 撞护栏会损失车辆健康（Esc 暂停）"
	else:
		_progress_label.text = "%s：0 / %s %s（0%%）" % [
			str(LevelManager.current.get("name", "")),
			_fmt_num(float(LevelManager.current.get("goal_value", 0.0))),
			str(LevelManager.current.get("unit", "")),
		]
	_hud.add_child(_progress_label)

func _build_scenery_label() -> void:
	_scenery_label = Label.new()
	_scenery_label.name = "SceneryLabel"
	_scenery_label.anchor_left = 0.5
	_scenery_label.anchor_right = 0.5
	_scenery_label.offset_left = -360.0
	_scenery_label.offset_right = 360.0
	_scenery_label.offset_top = 52.0
	_scenery_label.offset_bottom = 82.0
	_scenery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scenery_label.add_theme_font_size_override("font_size", 20)
	_scenery_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.78, 1.0))
	_scenery_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_scenery_label.add_theme_constant_override("outline_size", 3)
	_scenery_label.text = ""
	_hud.add_child(_scenery_label)

func _on_scenery_distance(distance: float) -> void:
	var name: String = _road.get_scenery_label(distance)
	if name == _last_scenery:
		return
	_last_scenery = name
	_scenery_label.text = "" if name.is_empty() else "沿途风景 · %s" % name

## 车机屏：实时显示下一个服务区与下一个未收录观景点的沿路距离
func _on_distance_for_screen(distance: float) -> void:
	if _facility_guide == null:
		return
	var captured: Array = []
	if _viewpoint_tracker != null:
		captured = _viewpoint_tracker.get_captured_ids()
	var info: Dictionary = _facility_guide.update(distance, captured)
	var service_text := str(info.get("service", ""))
	var viewpoint_text := str(info.get("viewpoint", ""))
	# 无尽公路没有服务区：主行改显示下一个观景点，副行标注当前模式
	if service_text.is_empty():
		var mode_label := "无尽公路" if LevelManager.current.is_empty() \
			else str(LevelManager.current.get("name", "行驶中"))
		if not viewpoint_text.is_empty():
			service_text = viewpoint_text
			viewpoint_text = mode_label
		else:
			service_text = mode_label
	_cockpit.set_screen_text(service_text, viewpoint_text)

func _on_progress_changed(text: String, _ratio: float) -> void:
	_progress_label.text = text

## 护栏刮蹭：进入刮蹭态（state=1）时播一次撞击音；车损按撞击瞬间车速扣一次
func _on_vehicle_state_changed(state: int) -> void:
	if state != 1:
		return
	AudioManager.play_impact(1.0)
	if _damage != null:
		_damage.on_impact(_vehicle.get_speed())

## 地表状态切换音效表现：湿（过水）淡入雨声；雪路风声略降，避免与打滑反馈抢注意力
func _on_surface_changed(kind: int) -> void:
	AudioManager.set_ambient("rain", 1.0 if kind == 1 else 0.0)
	AudioManager.set_ambient("wind", 0.5 if kind != 2 else 0.3)

## 撞上交通车辆：播一次撞击音（减速已在 TrafficSystem 内施加，扣分由结算层采集）
func _on_traffic_collided(_impact_speed: float) -> void:
	AudioManager.play_impact(1.0)

func _fmt_num(v: float) -> String:
	if v < 10000.0:
		return "%.0f" % v
	return "%.1f万" % (v / 10000.0)

# ---------------------------------------------------------------- 暂停与结算

func _unhandled_input(event: InputEvent) -> void:
	# 暂停键可改绑（pause_game）；通关结算界面打开时不再响应。
	# 设置页打开时，暂停键优先关闭设置页，避免在暂停层下面继续切换暂停状态
	if event.is_action_pressed("pause_game") and _win_layer == null:
		if _settings_layer != null:
			_close_driving_settings()
		else:
			_toggle_pause()
		return
	# E 拍照：是否"停在观景点内"由逻辑层判定，这里只转交输入
	if event.is_action_pressed("interact") and _win_layer == null \
			and _pause_layer == null and _settings_layer == null:
		if _viewpoint_tracker != null and _viewpoint_tracker.capture():
			AudioManager.play_ui("click")

func _toggle_pause() -> void:
	if _pause_layer != null:
		_resume()
		return
	get_tree().paused = true
	_pause_layer = _build_overlay("已暂停", [
		["继续行驶", _resume],
		["驾驶设置", _open_driving_settings],
		["返回主菜单", _go_main_menu],
	])
	_refresh_touch_active()

## 恢复默认：重载基础配置后补上关卡覆盖，随后组件各自的信号处理会刷新参数
func _on_driving_settings_changed(section: String) -> void:
	if section == "reset":
		LevelManager.apply_to(ConfigManager)
		DrivingSettings.apply_to(ConfigManager)

func _open_driving_settings() -> void:
	if _settings_layer != null or _pause_layer == null:
		return
	_settings_layer = CanvasLayer.new()
	_settings_layer.name = "DrivingSettingsLayer"
	_settings_layer.layer = 102
	_settings_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_settings_layer)
	# 隐藏暂停层，避免其按钮文字透过设置面板形成残影
	_pause_layer.visible = false
	var page := DrivingSettingsPage.new()
	page.in_game = true
	page.close_requested.connect(_close_driving_settings)
	page.restart_requested.connect(_restart_from_settings)
	_settings_layer.add_child(page)
	_refresh_touch_active()

func _close_driving_settings() -> void:
	if _settings_layer != null:
		_settings_layer.queue_free()
		_settings_layer = null
	if _pause_layer != null:
		_pause_layer.visible = true
	_refresh_touch_active()

## 服务区分布等生成期参数改完后重载本关（车辆与进度按新配置重新开始）
func _restart_from_settings() -> void:
	_close_driving_settings()
	get_tree().paused = false
	get_tree().reload_current_scene()

func _resume() -> void:
	get_tree().paused = false
	if _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null
	_refresh_touch_active()

func _on_level_completed() -> void:
	get_tree().paused = true
	var level_name := str(LevelManager.current.get("name", ""))
	var content: Control = null
	if _settlement != null:
		content = ResultPanel.build(_settlement.finalize(true))
	_win_layer = _build_overlay("通关！%s 圆满结束" % level_name, [
		["再来一次", _restart],
		["返回主菜单", _go_main_menu],
	], content)
	_refresh_touch_active()

## 车损归零：暂停并弹出结算层，避免车辆继续前进
func _on_vehicle_destroyed() -> void:
	if _win_layer != null:
		return
	get_tree().paused = true
	AudioManager.play_impact(1.0)
	var content: Control = null
	if _settlement != null:
		content = ResultPanel.build(_settlement.finalize(false))
	_win_layer = _build_overlay("车辆损毁 · 行程结束", [
		["重新开始", _restart],
		["返回主菜单", _go_main_menu],
	], content)
	_refresh_touch_active()

func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _go_main_menu() -> void:
	get_tree().paused = false
	LevelManager.current = {}
	AudioManager.set_ambient("wind", 0.0)
	AudioManager.set_ambient("rain", 0.0)
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")

# ---------------------------------------------------------------- 触屏与返回键

func _setup_touch_controls() -> void:
	if not TouchControls.should_enable():
		return
	_touch_controls = TouchControls.new()
	_touch_controls.name = "TouchControls"
	_hud.add_child(_touch_controls)
	_refresh_touch_active()

## 暂停 / 设置 / 结算任一弹层打开时都收起触屏控件并释放输入。
func _refresh_touch_active() -> void:
	if _touch_controls == null:
		return
	var active := (not get_tree().paused and _pause_layer == null
		and _settings_layer == null and _win_layer == null)
	_touch_controls.set_active(active)

## Android 返回键：设置页 > 结算页 > 暂停页 > 打开暂停，逐级返回。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_android_back()

func _on_android_back() -> void:
	if _loading_layer != null:
		return
	if _settings_layer != null:
		_close_driving_settings()
	elif _win_layer != null:
		_go_main_menu()
	elif _pause_layer != null:
		_resume()
	else:
		_toggle_pause()

# ---------------------------------------------------------------- 触屏自检

## --touch-shot：模拟两指「右转 + 油门」，再点按一次手刹，校验动作分发与布局。
func _run_touch_shot() -> void:
	await get_tree().create_timer(0.6).timeout
	if _touch_controls == null:
		push_error("TOUCH_SELFTEST FAIL：TouchControls 未创建")
		get_tree().quit(1)
		return
	var steer_pos := _touch_controls.get_button_center("steer_right")
	var throttle_pos := _touch_controls.get_button_center("throttle")
	var speed_before: float = _vehicle.get_speed()
	_send_screen_touch(0, steer_pos, true)
	_send_screen_touch(1, throttle_pos, true)
	await get_tree().create_timer(0.9).timeout
	var throttle_ok: bool = Input.is_action_pressed("throttle")
	var steer_ok: bool = Input.get_axis("steer_left", "steer_right") > 0.5
	var moved: bool = _vehicle.get_speed() > speed_before + 0.5
	await _save_shot("touch_01_pressed")
	_send_screen_touch(0, steer_pos, false)
	_send_screen_touch(1, throttle_pos, false)
	await get_tree().create_timer(0.3).timeout
	var released_ok: bool = not Input.is_action_pressed("throttle")
	await _save_shot("touch_02_released")

	var parking_pos := _touch_controls.get_button_center("parking_brake")
	_send_screen_touch(2, parking_pos, true)
	await get_tree().create_timer(0.1).timeout
	_send_screen_touch(2, parking_pos, false)
	await get_tree().create_timer(0.3).timeout
	var parking_ok: bool = _vehicle.is_parked()
	await _save_shot("touch_03_parking")

	# 停车环视：单指在画面中上部拖动，应切到 OrbitView 相机
	await get_tree().create_timer(0.8).timeout
	var look_point := get_viewport().get_visible_rect().size * Vector2(0.5, 0.4)
	_send_screen_touch(4, look_point, true)
	await get_tree().process_frame
	for i in range(6):
		_send_screen_drag(4, look_point + Vector2(18.0 * (i + 1), 0.0), Vector2(18.0, 0.0))
	await get_tree().create_timer(0.1).timeout
	var look_cam := get_viewport().get_camera_3d()
	var look_ok: bool = look_cam != null and look_cam.name == "OrbitView"
	await _save_shot("touch_04_look")
	_send_screen_touch(4, look_point, false)
	await get_tree().create_timer(0.3).timeout

	# 点按暂停 → 触屏控件应隐藏并释放；再用返回键恢复
	var pause_pos := _touch_controls.get_button_center("pause_game")
	_send_screen_touch(3, pause_pos, true)
	await get_tree().create_timer(0.1).timeout
	_send_screen_touch(3, pause_pos, false)
	await get_tree().create_timer(0.2).timeout
	var paused_ok: bool = get_tree().paused and not _touch_controls.visible
	_on_android_back()
	await get_tree().create_timer(0.2).timeout
	var resumed_ok: bool = not get_tree().paused and _touch_controls.visible

	var pass_all: bool = (throttle_ok and steer_ok and moved and released_ok
		and parking_ok and look_ok and paused_ok and resumed_ok)
	print("TOUCH_SELFTEST %s throttle=%s steer=%s moved=%s released=%s parking=%s look=%s paused=%s resumed=%s" % [
		"PASS" if pass_all else "FAIL", throttle_ok, steer_ok, moved, released_ok,
		parking_ok, look_ok, paused_ok, resumed_ok])
	get_tree().quit(0 if pass_all else 1)


func _send_screen_touch(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)


func _send_screen_drag(index: int, position: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	event.relative = relative
	Input.parse_input_event(event)

## 通用弹层：半透明遮罩 + 面板 + 标题 + 可选内容 + 按钮组（暂停态下可用）
func _build_overlay(title: String, actions: Array, content: Control = null) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuUI.panel_style())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	var title_label := Label.new()
	title_label.text = title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 40)
	title_label.add_theme_color_override("font_color", MenuUI.COL_ACCENT)
	vbox.add_child(title_label)

	if content != null:
		vbox.add_child(content)

	var first_button: Button
	for action: Array in actions:
		var btn := Button.new()
		btn.text = str(action[0])
		btn.custom_minimum_size = Vector2(320.0, 56.0)
		MenuUI.style_button(btn, 24)
		var callback: Callable = action[1]
		btn.pressed.connect(callback)
		if first_button == null:
			first_button = btn
		vbox.add_child(btn)
	if first_button != null:
		first_button.grab_focus()
	return layer
