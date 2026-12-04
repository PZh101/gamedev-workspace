class_name ArHud
extends CockpitPart
## 挡风玻璃内侧的半透明投影：文字（▲ 加速 / ▼ 减速）+ 连续进度条。
##
## ## 分层约定
## 逻辑层不感知 UI，只输出物理量（纵向加速度）；
## 显示阈值、迟滞、淡入淡出、配色全部封装在本组件内。
## 这样"换个触发阈值"只改 config，"换提示样式"只改这个文件。
##
## ## 为什么需要迟滞
## 物理层给的是逐帧瞬时值（含坡度、风阻、护栏摩擦），
## 在阈值附近会反复穿越，直接用会闪成一片。做法是：
##   1. 先低通平滑，滤掉抖动；
##   2. 进入提示用严格阈值，退出提示用放宽阈值（release_ratio）。

var _root: Node3D
var _text: Label3D
var _fill: MeshInstance3D
var _fill_material: StandardMaterial3D
var _base_material: StandardMaterial3D

var _state: int = 0             # 1 加速 / -1 减速 / 0 静默（带迟滞，防抖）
var _alpha: float = 0.0         # 当前实际透明度（淡入淡出用）
var _accel_target: float = 0.0  # 逻辑层给的原始加速度
var _accel_smooth: float = 0.0  # 平滑后的加速度，避免物理抖动导致文字跳变

# 可调参数（默认值会被 config 里的同名项覆盖）
var _position := Vector3(-0.33, 0.185, -0.735)
var _tilt_deg: float = 8.0
var _font_size: int = 40
var _pixel_size: float = 0.00125
var _max_alpha: float = 0.82
var _accel_threshold: float = 0.9
var _decel_threshold: float = 1.1
var _release_ratio: float = 0.45
var _bar_full_accel: float = 8.0
var _bar_width: float = 0.26
var _bar_height: float = 0.010
var _bar_y: float = -0.032
var _base_alpha: float = 0.45
var _color_accel := Color(0.30, 0.96, 0.80)
var _color_decel := Color(1.0, 0.74, 0.26)

func _build() -> void:
	_position = CockpitConfig.vec3("cockpit", "ar_hud_position", _position)
	_tilt_deg = CockpitConfig.number("cockpit", "ar_hud_tilt_deg", _tilt_deg)
	_font_size = CockpitConfig.integer("cockpit", "ar_hud_font_size", _font_size)
	_pixel_size = CockpitConfig.number("cockpit", "ar_hud_pixel_size", _pixel_size)
	_max_alpha = CockpitConfig.number("cockpit", "ar_hud_alpha", _max_alpha)
	_accel_threshold = CockpitConfig.number(
		"cockpit", "ar_hud_accel_threshold", _accel_threshold
	)
	_decel_threshold = CockpitConfig.number(
		"cockpit", "ar_hud_decel_threshold", _decel_threshold
	)
	_release_ratio = CockpitConfig.number(
		"cockpit", "ar_hud_release_ratio", _release_ratio
	)
	_bar_full_accel = CockpitConfig.number(
		"cockpit", "ar_hud_bar_full_accel", _bar_full_accel
	)
	_bar_width = CockpitConfig.number("cockpit", "ar_hud_bar_width", _bar_width)
	_bar_height = CockpitConfig.number("cockpit", "ar_hud_bar_height", _bar_height)
	_bar_y = CockpitConfig.number("cockpit", "ar_hud_bar_y", _bar_y)
	_base_alpha = CockpitConfig.number(
		"cockpit", "ar_hud_bar_base_alpha", _base_alpha
	)
	_color_accel = CockpitConfig.color("cockpit", "ar_hud_color_accel", _color_accel)
	_color_decel = CockpitConfig.color("cockpit", "ar_hud_color_decel", _color_decel)

	_root = Node3D.new()
	_root.name = "ARHud"
	_root.position = _position
	_root.rotation.x = deg_to_rad(_tilt_deg)
	_root.visible = false
	add_child(_root)

	_text = Label3D.new()
	_text.name = "ARText"
	_text.text = ""
	_text.font_size = _font_size
	_text.pixel_size = _pixel_size
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 半透明投影需要一圈淡描边，否则在亮天空/亮路面上会糊掉
	_text.outline_size = CockpitDimensions.AR_TEXT_OUTLINE
	_text.outline_modulate = CockpitDimensions.AR_TEXT_OUTLINE_COLOR
	_text.render_priority = 2
	_text.layers = CarDimensions.COCKPIT_RENDER_LAYER
	_text.position = Vector3(0.0, CockpitDimensions.AR_TEXT_OFFSET_Y, 0.0)
	_text.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_root.add_child(_text)

	_build_bar()

# ---------------------------------------------------------------- 进度条
func _build_bar() -> void:
	# 深色底槽
	var base_mesh := QuadMesh.new()
	base_mesh.size = Vector2(
		_bar_width + CockpitDimensions.AR_BAR_BASE_PAD,
		_bar_height + CockpitDimensions.AR_BAR_BASE_PAD_H
	)
	var base := MeshInstance3D.new()
	base.name = "ARBarBase"
	base.mesh = base_mesh
	var base_mat := StandardMaterial3D.new()
	base_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	base_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# 投影语义：像投在玻璃上的光，不会被仪表台外壳的深度关系截掉半截
	base_mat.no_depth_test = true
	base_mat.albedo_color = Color(0.02, 0.03, 0.05, 0.0)
	base.material_override = base_mat
	base.position = Vector3(0.0, _bar_y, CockpitDimensions.AR_BAR_BASE_Z)
	base.layers = CarDimensions.COCKPIT_RENDER_LAYER
	_root.add_child(base)
	_base_material = base_mat

	# 填充条：单位宽四边面，运行时用 scale.x 表示进度
	var fill_mesh := QuadMesh.new()
	fill_mesh.size = Vector2(1.0, _bar_height - CockpitDimensions.AR_BAR_FILL_INSET)
	_fill = MeshInstance3D.new()
	_fill.name = "ARBarFill"
	_fill.mesh = fill_mesh
	var fill_mat := StandardMaterial3D.new()
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fill_mat.no_depth_test = true
	fill_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_fill.material_override = fill_mat
	_fill.position = Vector3(-_bar_width * 0.5, _bar_y, 0.0)
	_fill.scale = Vector3(0.001, 1.0, 1.0)
	_fill.layers = CarDimensions.COCKPIT_RENDER_LAYER
	_root.add_child(_fill)
	_fill_material = fill_mat

# ---------------------------------------------------------------- 每帧更新
## 接收逻辑层的纵向加速度（m/s²，正=加速、负=减速）。
## 这里只记录原始值，平滑与阈值判断在 update() 内完成。
func set_accel(accel: float) -> void:
	_accel_target = accel

func _process(delta: float) -> void:
	update(delta)

func update(delta: float) -> void:
	if _root == null:
		return

	# 先低通平滑再判断，否则文字会在阈值附近反复闪烁
	_accel_smooth = lerpf(_accel_smooth, _accel_target, 1.0 - exp(-14.0 * delta))

	# 迟滞：进入提示需要超过阈值，退出时阈值按 release_ratio 放宽，避免临界抖动
	var show_accel := _accel_threshold
	var show_decel := _decel_threshold
	if _state > 0:
		show_accel *= _release_ratio
	elif _state < 0:
		show_decel *= _release_ratio

	var state := 0
	if _accel_smooth >= show_accel:
		state = 1
	elif _accel_smooth <= -show_decel:
		state = -1

	# 提示色：淡出阶段（state=0）沿用上一帧的色相，避免"加速"变黄再消失
	var accent := _color_accel
	if state < 0 or (state == 0 and _state < 0):
		accent = _color_decel
	if state != 0 and state != _state:
		_text.text = "▲ 加速" if state > 0 else "▼ 减速"
	_state = state

	var target_alpha := _max_alpha if state != 0 else 0.0
	_alpha = move_toward(_alpha, target_alpha, delta * 3.2)

	if _alpha <= 0.002:
		_root.visible = false
		return
	_root.visible = true

	_text.modulate = Color(accent.r, accent.g, accent.b, _alpha)

	# 进度条：深色底槽 + 随加速度增长的连续填充条（不用分段虚线）
	if _base_material != null:
		_base_material.albedo_color = Color(
			0.02, 0.03, 0.05, _alpha * _base_alpha
		)
	if _fill != null and _fill_material != null:
		var ratio := 0.0
		if state != 0:
			ratio = clampf(
				absf(_accel_smooth) / maxf(_bar_full_accel, 0.001), 0.0, 1.0
			)
			# 起始至少留一小段，避免刚过阈值时看起来"没反应"
			ratio = maxf(ratio, CockpitDimensions.AR_BAR_MIN_RATIO)
		var fill_width := _bar_width * ratio
		_fill.scale.x = maxf(fill_width, 0.001)
		_fill.position.x = -_bar_width * 0.5 + fill_width * 0.5
		_fill_material.albedo_color = Color(
			accent.r, accent.g, accent.b, _alpha * 0.95
		)
