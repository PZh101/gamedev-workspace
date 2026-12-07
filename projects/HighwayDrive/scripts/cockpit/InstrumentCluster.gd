class_name InstrumentCluster
extends CockpitPart
## 仪表组：左侧圆表（指针 + 刻度 + 数字）+ 右侧数字信息屏。
##
## 嵌在 CarBody 挖出的安装座里的一整块仪表面板。
## 安装座由 CarDashboard 提供（从台面长出来的楔形），这里只画面板本身。
##
## 尺寸按真车定：主表盘直径 164mm（真车主表约 180mm），
## 刻度条要够长够亮，否则在驾驶视角里就是一圈看不清的细线。
##
## 组件自己持有车速 / 转向 / 里程 / 碰撞状态，
## 对外只暴露语义化的 setter，渲染细节不外泄。

var _dial_max: float = 180.0
var _dial_sweep: float = 270.0

var _needle_pivot: Node3D
var _digital_speed: Label3D
var _digital_info: Label3D

# 当前读数（由外部写入，触发一次刷新）
var _speed: float = 0.0
var _steer_angle: float = 0.0
var _odometer: float = 0.0
var _boundary_hit: bool = false

func _build() -> void:
	_dial_max = CockpitConfig.number("cockpit", "speedometer_max", _dial_max)
	_dial_sweep = CockpitConfig.number("cockpit", "speedometer_sweep_deg", _dial_sweep)

	var cluster_pos := CockpitConfig.vec3(
		"cockpit", "instrument_position", CarDimensions.CLUSTER_POS
	)
	var tilt := deg_to_rad(CockpitConfig.number(
		"cockpit", "instrument_tilt_deg", CarDimensions.CLUSTER_TILT_DEG
	))
	var size := CockpitConfig.vec2(
		"cockpit", "instrument_size", CarDimensions.CLUSTER_SIZE
	)

	var cluster := Node3D.new()
	cluster.name = "InstrumentPanel"
	cluster.position = cluster_pos
	# 面板法线朝向驾驶员并上仰：绕 X 轴负转 tilt
	cluster.rotation.x = -tilt
	add_child(cluster)

	_build_face(cluster, size)
	_build_dial(cluster)
	_build_screen(cluster)
	_refresh()

# ---------------------------------------------------------------- 面板底板
func _build_face(cluster: Node3D, size: Vector2) -> void:
	var face := MeshInstance3D.new()
	face.name = "ClusterFace"
	var face_mesh := BoxMesh.new()
	face_mesh.size = Vector3(
		size.x * CockpitDimensions.FACE_SIZE_RATIO.x,
		size.y * CockpitDimensions.FACE_SIZE_RATIO.y,
		CockpitDimensions.FACE_DEPTH
	)
	face.mesh = face_mesh
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.045, 0.055, 0.075)
	face_mat.roughness = 0.5
	face.material_override = face_mat
	face.position = Vector3(0.0, 0.0, CockpitDimensions.FACE_Z)
	face.layers = CarDimensions.COCKPIT_RENDER_LAYER
	cluster.add_child(face)

# ---------------------------------------------------------------- 指针表盘
func _build_dial(cluster: Node3D) -> void:
	var dial_x := CockpitDimensions.DIAL_X
	var dial_y := CockpitDimensions.DIAL_Y
	var dial_r := CockpitDimensions.DIAL_R

	var dial := MeshInstance3D.new()
	dial.name = "SpeedDial"
	var dial_mesh := CylinderMesh.new()
	dial_mesh.top_radius = dial_r
	dial_mesh.bottom_radius = dial_r
	dial_mesh.height = CockpitDimensions.DIAL_DEPTH
	dial.mesh = dial_mesh
	var dial_mat := StandardMaterial3D.new()
	dial_mat.albedo_color = Color(0.10, 0.12, 0.16)
	dial_mat.roughness = 0.5
	dial.material_override = dial_mat
	dial.position = Vector3(dial_x, dial_y, CockpitDimensions.DIAL_Z)
	dial.rotation.x = deg_to_rad(90.0)
	dial.layers = CarDimensions.COCKPIT_RENDER_LAYER
	cluster.add_child(dial)

	var rim := MeshInstance3D.new()
	rim.name = "SpeedRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = dial_r - CockpitDimensions.RIM_INNER_MARGIN
	rim_mesh.outer_radius = dial_r + CockpitDimensions.RIM_OUTER_MARGIN
	rim.mesh = rim_mesh
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.62, 0.66, 0.71)
	rim_mat.metallic = 0.55
	rim_mat.roughness = 0.32
	rim.material_override = rim_mat
	rim.position = Vector3(dial_x, dial_y, CockpitDimensions.RIM_Z)
	# TorusMesh 默认躺在水平面，必须立起来与表盘共面，否则会变成一根横杠
	rim.rotation.x = deg_to_rad(90.0)
	rim.layers = CarDimensions.COCKPIT_RENDER_LAYER
	cluster.add_child(rim)

	var tick_step := _dial_max / float(CockpitDimensions.DIAL_TICK_COUNT)
	for i in range(CockpitDimensions.DIAL_TICK_COUNT + 1):
		var value := tick_step * float(i)
		var ratio := value / _dial_max
		var angle := deg_to_rad(
			CockpitDimensions.DIAL_START_DEG + _dial_sweep * ratio
		)
		var is_major := i % CockpitDimensions.DIAL_MAJOR_EVERY == 0

		var tick := MeshInstance3D.new()
		tick.name = "Tick%d" % i
		var tick_mesh := BoxMesh.new()
		tick_mesh.size = Vector3(
			CockpitDimensions.TICK_WIDTH,
			CockpitDimensions.TICK_LEN_MAJOR if is_major else CockpitDimensions.TICK_LEN_MINOR,
			CockpitDimensions.TICK_DEPTH
		)
		tick.mesh = tick_mesh
		var tick_mat := StandardMaterial3D.new()
		# 主次刻度亮度差不能太大：指针转到哪一侧，那一侧的刻度都要看得清。
		# 次级刻度过暗时，仪表在部分角度下几乎"消失"。
		tick_mat.albedo_color = (
			CockpitDimensions.TICK_COLOR_MAJOR
			if is_major
			else CockpitDimensions.TICK_COLOR_MINOR
		)
		tick_mat.emission_enabled = true
		tick_mat.emission = CockpitDimensions.TICK_EMISSION
		tick_mat.emission_energy_multiplier = CockpitDimensions.TICK_EMISSION_ENERGY
		tick.material_override = tick_mat
		tick.position = Vector3(
			dial_x + sin(angle) * (dial_r - CockpitDimensions.DIAL_TICK_R),
			dial_y + cos(angle) * (dial_r - CockpitDimensions.DIAL_TICK_R),
			CockpitDimensions.TICK_Z
		)
		tick.rotation.z = -angle
		tick.layers = CarDimensions.COCKPIT_RENDER_LAYER
		cluster.add_child(tick)

		if is_major:
			var number := Label3D.new()
			number.name = "DialNumber%d" % i
			number.text = str(int(value))
			number.font_size = CockpitDimensions.NUMBER_FONT_SIZE
			number.pixel_size = CockpitDimensions.NUMBER_PIXEL_SIZE
			number.modulate = Color(0.92, 0.95, 1.0)
			number.alpha_cut = Label3D.ALPHA_CUT_DISCARD
			number.position = Vector3(
				dial_x + sin(angle) * (dial_r - CockpitDimensions.DIAL_NUMBER_R),
				dial_y + cos(angle) * (dial_r - CockpitDimensions.DIAL_NUMBER_R),
				CockpitDimensions.NUMBER_Z
			)
			number.layers = CarDimensions.COCKPIT_RENDER_LAYER
			cluster.add_child(number)

	var unit := Label3D.new()
	unit.name = "DialUnit"
	unit.text = "km/h"
	unit.font_size = CockpitDimensions.UNIT_FONT_SIZE
	unit.pixel_size = CockpitDimensions.NUMBER_PIXEL_SIZE
	unit.modulate = CockpitDimensions.UNIT_COLOR
	unit.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	unit.position = Vector3(
		dial_x, dial_y + CockpitDimensions.UNIT_OFFSET_Y, CockpitDimensions.NUMBER_Z
	)
	unit.layers = CarDimensions.COCKPIT_RENDER_LAYER
	cluster.add_child(unit)

	_needle_pivot = Node3D.new()
	_needle_pivot.name = "NeedlePivot"
	_needle_pivot.position = Vector3(dial_x, dial_y, CockpitDimensions.NEEDLE_PIVOT_Z)
	cluster.add_child(_needle_pivot)

	var needle := MeshInstance3D.new()
	needle.name = "Needle"
	var needle_mesh := BoxMesh.new()
	needle_mesh.size = CockpitDimensions.NEEDLE_SIZE
	needle.mesh = needle_mesh
	var needle_mat := StandardMaterial3D.new()
	needle_mat.albedo_color = CockpitDimensions.NEEDLE_COLOR
	needle.material_override = needle_mat
	needle.position = Vector3(0.0, CockpitDimensions.NEEDLE_OFFSET_Y, 0.0)
	needle.layers = CarDimensions.COCKPIT_RENDER_LAYER
	_needle_pivot.add_child(needle)

	var cap := MeshInstance3D.new()
	cap.name = "NeedleCap"
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = CockpitDimensions.NEEDLE_CAP_R
	cap_mesh.bottom_radius = CockpitDimensions.NEEDLE_CAP_R
	cap_mesh.height = CockpitDimensions.NEEDLE_CAP_H
	cap.mesh = cap_mesh
	cap.material_override = rim_mat
	cap.position = Vector3(0.0, 0.0, CockpitDimensions.NEEDLE_CAP_Z)
	cap.rotation.x = deg_to_rad(90.0)
	cap.layers = CarDimensions.COCKPIT_RENDER_LAYER
	_needle_pivot.add_child(cap)

# ---------------------------------------------------------------- 数字屏
func _build_screen(cluster: Node3D) -> void:
	var screen := MeshInstance3D.new()
	screen.name = "InfoScreen"
	var screen_mesh := BoxMesh.new()
	screen_mesh.size = CockpitDimensions.SCREEN_SIZE
	screen.mesh = screen_mesh
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.02, 0.03, 0.05)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.05, 0.13, 0.18)
	screen_mat.emission_energy_multiplier = 0.6
	screen.material_override = screen_mat
	screen.position = CockpitDimensions.SCREEN_POS
	screen.layers = CarDimensions.COCKPIT_RENDER_LAYER
	cluster.add_child(screen)

	_digital_speed = Label3D.new()
	_digital_speed.name = "DigitalSpeed"
	_digital_speed.font_size = CockpitDimensions.SPEED_FONT_SIZE
	_digital_speed.pixel_size = CockpitDimensions.SPEED_PIXEL_SIZE
	_digital_speed.modulate = CockpitDimensions.SPEED_COLOR
	_digital_speed.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	_digital_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_digital_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_digital_speed.position = CockpitDimensions.SPEED_POS
	_digital_speed.layers = CarDimensions.COCKPIT_RENDER_LAYER
	cluster.add_child(_digital_speed)

	_digital_info = Label3D.new()
	_digital_info.name = "DigitalInfo"
	_digital_info.font_size = CockpitDimensions.INFO_FONT_SIZE
	_digital_info.pixel_size = CockpitDimensions.INFO_PIXEL_SIZE
	_digital_info.modulate = CockpitDimensions.INFO_COLOR
	_digital_info.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	_digital_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_digital_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_digital_info.position = CockpitDimensions.INFO_POS
	_digital_info.layers = CarDimensions.COCKPIT_RENDER_LAYER
	cluster.add_child(_digital_info)

# ---------------------------------------------------------------- 读数接口
func set_speed(speed: float) -> void:
	_speed = speed
	_refresh()

func set_steer(angle: float) -> void:
	_steer_angle = angle
	_refresh()

func set_odometer(distance: float) -> void:
	_odometer = distance
	_refresh()

func set_vehicle_state(state: int) -> void:
	_boundary_hit = state != 0
	_refresh()

func _refresh() -> void:
	# 倒车速度是负值：指针不回摆，数字前加 R 表示倒挡
	var kmh := absf(_speed) * 3.6
	if _needle_pivot != null:
		var ratio := clampf(kmh / _dial_max, 0.0, 1.0)
		_needle_pivot.rotation.z = -deg_to_rad(
			CockpitDimensions.DIAL_START_DEG + _dial_sweep * ratio
		)
	if _digital_speed != null:
		var text := "%d km/h" % roundi(kmh)
		if _speed < -0.2:
			text = "R %s" % text
		_digital_speed.text = text
	if _digital_info != null:
		var state_text := "正常" if not _boundary_hit else "边界碰撞"
		_digital_info.text = "里程：%dkm\n转向：%d度\n%s" % [
			maxi(0, int(_odometer / 1000.0)),
			roundi(rad_to_deg(_steer_angle)),
			state_text
		]
