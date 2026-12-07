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

func _enter_tree() -> void:
	# 关卡配置覆盖必须在子节点读取配置（_ready）之前生效
	LevelManager.apply_to(ConfigManager)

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

## 轮下特效装配：挂在 Vehicle 下，监听地表状态与速度信号
func _wire_wheel_effects() -> void:
	var effects := WheelEffects.new()
	effects.name = "WheelEffects"
	_vehicle.add_child(effects)
	effects.connect_vehicle(_vehicle)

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
		_progress_label.text = "自由驾驶（Esc 暂停）"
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
	# 车机屏天气与风景名同源：换段时一起换（同段天气不变，不必每帧写）。
	var weather: Dictionary = _road.get_scenery_weather(distance)
	_cockpit.set_screen_text(
		str(weather.get("primary", "")), str(weather.get("secondary", ""))
	)

func _on_progress_changed(text: String, _ratio: float) -> void:
	_progress_label.text = text

## 护栏刮蹭音效：只在进入刮蹭态（state=1）时播一次，脱离护栏不响
func _on_vehicle_state_changed(state: int) -> void:
	if state == 1:
		AudioManager.play_impact(1.0)

## 地表状态切换音效表现：湿（过水）淡入雨声；雪路风声略降，避免与打滑反馈抢注意力
func _on_surface_changed(kind: int) -> void:
	AudioManager.set_ambient("rain", 1.0 if kind == 1 else 0.0)
	AudioManager.set_ambient("wind", 0.5 if kind != 2 else 0.3)

func _fmt_num(v: float) -> String:
	if v < 10000.0:
		return "%.0f" % v
	return "%.1f万" % (v / 10000.0)

# ---------------------------------------------------------------- 暂停与结算

func _unhandled_input(event: InputEvent) -> void:
	# Esc 暂停；通关结算界面打开时不再响应
	if event.is_action_pressed("ui_cancel") and _win_layer == null:
		_toggle_pause()

func _toggle_pause() -> void:
	if _pause_layer != null:
		_resume()
		return
	get_tree().paused = true
	_pause_layer = _build_overlay("已暂停", [
		["继续行驶", _resume],
		["返回主菜单", _go_main_menu],
	])

func _resume() -> void:
	get_tree().paused = false
	if _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null

func _on_level_completed() -> void:
	get_tree().paused = true
	var level_name := str(LevelManager.current.get("name", ""))
	_win_layer = _build_overlay("通关！%s 圆满结束" % level_name, [
		["再来一次", _restart],
		["返回主菜单", _go_main_menu],
	])

func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _go_main_menu() -> void:
	get_tree().paused = false
	LevelManager.current = {}
	AudioManager.set_ambient("wind", 0.0)
	AudioManager.set_ambient("rain", 0.0)
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")

## 通用弹层：半透明遮罩 + 面板 + 标题 + 按钮组（暂停态下可用）
func _build_overlay(title: String, actions: Array) -> CanvasLayer:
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
