extends Camera3D

const STEER_VISUAL_RATIO := 6.0
const WORLD_RENDER_LAYER := 1
const COCKPIT_RENDER_LAYER := 2
const BODY_RENDER_LAYER := 4
const DIAL_START_DEG := -135.0
const DIAL_TICK_COUNT := 18

var _interior: Node3D
var _wheel_group: Node3D
var _needle_pivot: Node3D
var _digital_speed: Label3D
var _digital_info: Label3D
var _vehicle: Node3D
var _mirror_cameras: Array[Camera3D] = []
var _mirror_sides: Array[float] = []
var _mirror_vps: Array[SubViewport] = []   # 后视镜副视口（轮询降频渲染，降低 GPU 开销）
var _frame_idx := 0
var _mirror_interval := 3
var _center_mirror_camera: Camera3D
var _mirror_camera_local := Vector3(1.05, 0.05, -0.98)
var _mirror_look_local := Vector3(2.0, -0.5, 6.0)
var _center_camera_local := Vector3(0.0, 0.52, -1.02)
var _center_look_local := Vector3(0.0, -0.06, 6.0)
var _dial_max: float = 180.0
var _dial_sweep: float = 270.0
var _speed: float = 0.0
var _steer_angle: float = 0.0
var _odometer: float = 0.0
var _boundary_hit: bool = false
var _cockpit_scale: float = 1.0

func _ready() -> void:
	_vehicle = get_parent() as Node3D
	_cockpit_scale = float(ConfigManager.get_value("cockpit", "scale", 1.0))
	var eye := _get_vector3_config("cockpit", "driver_eye_position", Vector3(-0.42, 0.30, 0.0))
	position = eye
	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.position = Vector3(-eye.x, 0.0, 0.0)
	_interior.scale = Vector3.ONE * _cockpit_scale
	add_child(_interior)
	cull_mask = WORLD_RENDER_LAYER | COCKPIT_RENDER_LAYER
	# 驾驶舱最近几何约 0.3m，near 从默认 0.05 抬到 0.2 可显著改善 far=3000m 时的
	# 深度缓冲精度，减少远处路面标线的 z-fighting 与闪烁
	near = float(ConfigManager.get_value("camera", "near", 0.2))
	far = float(ConfigManager.get_value("camera", "far", 3000.0))
	make_current()
	_build_interior()
	_build_mirrors()
	_mirror_interval = maxi(1, int(ConfigManager.get_value("camera", "mirror_update_interval", 3)))
	_sync_mirror_cameras()
	_update_instrument()

func _process(_delta: float) -> void:
	_sync_mirror_cameras()
	# 后视镜降频轮询：每 N 帧只刷新一个副视口（整体世界渲染次数 3→1），
	# 镜像内容小且位于视野边缘，20Hz 左右的刷新肉眼几乎无感
	_frame_idx += 1
	if _mirror_interval > 1 and not _mirror_vps.is_empty():
		if _frame_idx % _mirror_interval == 0:
			var vp := _mirror_vps[(_frame_idx / _mirror_interval) % _mirror_vps.size()]
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func set_steer_visual(steer_angle: float) -> void:
	_steer_angle = steer_angle
	if _wheel_group != null:
		_wheel_group.rotation.y = steer_angle * STEER_VISUAL_RATIO
	_update_instrument()

func set_speed_reading(speed: float) -> void:
	_speed = speed
	_update_instrument()

func set_odometer_reading(distance: float) -> void:
	_odometer = distance
	_update_instrument()

func set_vehicle_state(state: int) -> void:
	_boundary_hit = state != 0
	_update_instrument()

func _update_instrument() -> void:
	var kmh := _speed * 3.6
	if _needle_pivot != null:
		var ratio := clampf(kmh / _dial_max, 0.0, 1.0)
		_needle_pivot.rotation.z = -deg_to_rad(DIAL_START_DEG + _dial_sweep * ratio)
	if _digital_speed != null:
		_digital_speed.text = "速度：%d km/h" % roundi(kmh)
	if _digital_info != null:
		var state_text := "正常" if not _boundary_hit else "边界碰撞"
		_digital_info.text = "里程：%dkm\n转向：%d度\n%s" % [
			maxi(0, int(_odometer / 1000.0)),
			roundi(rad_to_deg(_steer_angle)),
			state_text
		]

func _build_interior() -> void:
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.72, 0.15, 0.12)

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.17, 0.19)

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.42, 0.44, 0.48)

	# 车身侧面与车尾：只出现在后视镜里，避免驾驶舱视角露出红色侧板
	var side_mesh := BoxMesh.new()
	side_mesh.size = Vector3(0.06, 0.30, 2.4)
	for side in [-1.0, 1.0]:
		var panel := MeshInstance3D.new()
		panel.name = "BodySide"
		panel.mesh = side_mesh
		panel.material_override = body
		panel.position = Vector3(side * 0.98, -0.60, -0.6)
		panel.layers = BODY_RENDER_LAYER
		_interior.add_child(panel)

	var tail := MeshInstance3D.new()
	tail.name = "BodyTail"
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(1.84, 0.30, 0.08)
	tail.mesh = tail_mesh
	tail.material_override = body
	tail.position = Vector3(0.0, -0.60, 0.55)
	tail.layers = BODY_RENDER_LAYER
	_interior.add_child(tail)

	# 引擎盖与两侧翼子板：从驾驶位能看到车头轮廓和车身宽度
	var hood := MeshInstance3D.new()
	hood.name = "Hood"
	var hood_mesh := BoxMesh.new()
	hood_mesh.size = Vector3(1.90, 0.06, 1.90)
	hood.mesh = hood_mesh
	hood.material_override = body
	hood.position = Vector3(0.0, -0.45, -2.30)
	_interior.add_child(hood)

	var fender_mesh := BoxMesh.new()
	fender_mesh.size = Vector3(0.18, 0.09, 1.8)
	for side in [-1.0, 1.0]:
		var fender := MeshInstance3D.new()
		fender.name = "Fender"
		fender.mesh = fender_mesh
		fender.material_override = body
		fender.position = Vector3(side * 0.98, -0.44, -2.1)
		_interior.add_child(fender)

	var crease_mat := StandardMaterial3D.new()
	crease_mat.albedo_color = Color(0.50, 0.10, 0.08)
	for side in [-1.0, 1.0]:
		var crease := MeshInstance3D.new()
		crease.name = "HoodCrease"
		var crease_mesh := BoxMesh.new()
		crease_mesh.size = Vector3(0.02, 0.008, 1.7)
		crease.mesh = crease_mesh
		crease.material_override = crease_mat
		crease.position = Vector3(side * 0.66, -0.413, -2.2)
		_interior.add_child(crease)

	# 挡风玻璃下沿
	var cowl := MeshInstance3D.new()
	cowl.name = "Cowl"
	var cowl_mesh := BoxMesh.new()
	cowl_mesh.size = Vector3(1.90, 0.05, 0.18)
	cowl.mesh = cowl_mesh
	cowl.material_override = dark
	cowl.position = Vector3(0.0, -0.44, -1.42)
	cowl.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(cowl)

	# 车顶：浅色顶棚 + 细上沿，避免大面积黑块压住视野
	var headliner := StandardMaterial3D.new()
	headliner.albedo_color = Color(0.26, 0.27, 0.29)

	var header := MeshInstance3D.new()
	header.name = "WindshieldHeader"
	var header_mesh := BoxMesh.new()
	header_mesh.size = Vector3(2.3, 0.05, 0.14)
	header.mesh = header_mesh
	header.material_override = headliner
	header.position = Vector3(0.0, 0.72, -1.32)
	header.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(header)

	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(2.3, 0.05, 1.15)
	roof.mesh = roof_mesh
	roof.material_override = headliner
	roof.position = Vector3(0.0, 0.76, -0.75)
	roof.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(roof)

	for side in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		pillar.name = "APillar"
		var pillar_mesh := BoxMesh.new()
		pillar_mesh.size = Vector3(0.05, 1.10, 0.10)
		pillar.mesh = pillar_mesh
		pillar.material_override = dark
		pillar.position = Vector3(side * 0.98, 0.10, -1.28)
		pillar.rotation.z = deg_to_rad(side * -10.0)
		pillar.layers = COCKPIT_RENDER_LAYER
		_interior.add_child(pillar)

	# 仪表台：主体 + 顶面软包 + 出风口 + 饰条，避免一整块无造型深色板
	var dash := MeshInstance3D.new()
	dash.name = "Dashboard"
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(2.2, 0.33, 0.52)
	dash.mesh = dash_mesh
	dash.material_override = dark
	dash.position = Vector3(0.0, -0.585, -1.04)
	dash.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(dash)

	var dash_pad_mat := StandardMaterial3D.new()
	dash_pad_mat.albedo_color = Color(0.21, 0.22, 0.24)

	var trim_line := MeshInstance3D.new()
	trim_line.name = "DashboardTrim"
	var trim_line_mesh := BoxMesh.new()
	trim_line_mesh.size = Vector3(2.0, 0.01, 0.02)
	trim_line.mesh = trim_line_mesh
	var trim_line_mat := StandardMaterial3D.new()
	trim_line_mat.albedo_color = Color(0.46, 0.48, 0.52)
	trim_line.material_override = trim_line_mat
	trim_line.position = Vector3(0.0, -0.415, -0.784)
	trim_line.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(trim_line)

	var vent_mesh := BoxMesh.new()
	vent_mesh.size = Vector3(0.13, 0.05, 0.015)
	for vent_x in [0.30, 0.52]:
		var vent := MeshInstance3D.new()
		vent.name = "DashVent"
		vent.mesh = vent_mesh
		var vent_mat := StandardMaterial3D.new()
		vent_mat.albedo_color = Color(0.06, 0.07, 0.08)
		vent.material_override = vent_mat
		vent.position = Vector3(vent_x, -0.52, -0.778)
		vent.layers = COCKPIT_RENDER_LAYER
		_interior.add_child(vent)

	# 左右车门上沿与扶手：勾出车内两侧轮廓
	var sill_mesh := BoxMesh.new()
	sill_mesh.size = Vector3(0.12, 0.05, 0.75)
	var armrest_mesh := BoxMesh.new()
	armrest_mesh.size = Vector3(0.10, 0.05, 0.45)
	for side in [-1.0, 1.0]:
		var sill := MeshInstance3D.new()
		sill.name = "DoorSill"
		sill.mesh = sill_mesh
		sill.material_override = dash_pad_mat
		sill.position = Vector3(side * 1.10, -0.38, -0.86)
		sill.layers = COCKPIT_RENDER_LAYER
		_interior.add_child(sill)

		var armrest := MeshInstance3D.new()
		armrest.name = "DoorArmrest"
		armrest.mesh = armrest_mesh
		armrest.material_override = dark
		armrest.position = Vector3(side * 1.10, -0.46, -0.72)
		armrest.layers = COCKPIT_RENDER_LAYER
		_interior.add_child(armrest)

	# 方向盘：倾斜支架 + 可转动盘体，转向时随 steer_angle 转动
	var wheel_rig := Node3D.new()
	wheel_rig.name = "SteeringRig"
	wheel_rig.position = _get_vector3_config(
		"cockpit", "steering_position", Vector3(-0.42, -0.48, -0.60)
	)
	wheel_rig.rotation.x = deg_to_rad(-68.0)
	_interior.add_child(wheel_rig)

	_wheel_group = Node3D.new()
	_wheel_group.name = "SteeringWheelGroup"
	wheel_rig.add_child(_wheel_group)

	var wheel := MeshInstance3D.new()
	wheel.name = "SteeringWheel"
	var wheel_mesh := TorusMesh.new()
	wheel_mesh.inner_radius = 0.18
	wheel_mesh.outer_radius = 0.215
	wheel.mesh = wheel_mesh
	wheel.material_override = dark
	wheel.layers = COCKPIT_RENDER_LAYER
	_wheel_group.add_child(wheel)

	var spoke := MeshInstance3D.new()
	spoke.name = "WheelSpoke"
	var spoke_mesh := BoxMesh.new()
	spoke_mesh.size = Vector3(0.40, 0.035, 0.02)
	spoke.mesh = spoke_mesh
	spoke.material_override = trim
	spoke.layers = COCKPIT_RENDER_LAYER
	_wheel_group.add_child(spoke)

	var hub := MeshInstance3D.new()
	hub.name = "WheelHub"
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.055
	hub_mesh.bottom_radius = 0.055
	hub_mesh.height = 0.035
	hub.mesh = hub_mesh
	hub.material_override = trim
	hub.layers = COCKPIT_RENDER_LAYER
	_wheel_group.add_child(hub)

	_build_instrument(dark)

func _build_instrument(dark: StandardMaterial3D) -> void:
	_dial_max = float(ConfigManager.get_value("cockpit", "speedometer_max", 180.0))
	_dial_sweep = float(ConfigManager.get_value("cockpit", "speedometer_sweep_deg", 270.0))
	var cluster_pos := _get_vector3_config(
		"cockpit", "instrument_position", Vector3(-0.42, -0.32, -0.76)
	)
	var tilt := deg_to_rad(float(ConfigManager.get_value("cockpit", "instrument_tilt_deg", 18.0)))
	var size: Array = ConfigManager.get_value("cockpit", "instrument_size", [0.58, 0.32])

	var cluster := Node3D.new()
	cluster.name = "InstrumentCluster"
	cluster.position = cluster_pos
	cluster.rotation.x = -tilt
	_interior.add_child(cluster)

	var shell_mat := StandardMaterial3D.new()
	shell_mat.albedo_color = Color(0.09, 0.10, 0.12)

	var housing := MeshInstance3D.new()
	housing.name = "ClusterHousing"
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(size[0], size[1], 0.10)
	housing.mesh = housing_mesh
	housing.material_override = shell_mat
	housing.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(housing)

	var face := MeshInstance3D.new()
	face.name = "ClusterFace"
	var face_mesh := BoxMesh.new()
	face_mesh.size = Vector3(size[0] * 0.90, size[1] * 0.84, 0.012)
	face.mesh = face_mesh
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.04, 0.05, 0.07)
	face.material_override = face_mat
	face.position = Vector3(0.0, 0.0, 0.052)
	face.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(face)

	var cowl := MeshInstance3D.new()
	cowl.name = "ClusterCowl"
	var cowl_mesh := BoxMesh.new()
	cowl_mesh.size = Vector3(size[0] * 0.95, 0.09, 0.16)
	cowl.mesh = cowl_mesh
	cowl.material_override = shell_mat
	cowl.position = Vector3(0.0, -size[1] * 0.5 - 0.02, 0.0)
	cowl.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(cowl)

	# 速度表盘：刻度、数字、指针
	var dial_x := -0.145
	var dial := MeshInstance3D.new()
	dial.name = "SpeedDial"
	var dial_mesh := CylinderMesh.new()
	dial_mesh.top_radius = 0.115
	dial_mesh.bottom_radius = 0.115
	dial_mesh.height = 0.004
	dial.mesh = dial_mesh
	var dial_mat := StandardMaterial3D.new()
	dial_mat.albedo_color = Color(0.07, 0.09, 0.13)
	dial.material_override = dial_mat
	dial.position = Vector3(dial_x, 0.0, 0.060)
	dial.rotation.x = deg_to_rad(90.0)
	dial.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(dial)

	var rim := MeshInstance3D.new()
	rim.name = "SpeedRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.112
	rim_mesh.outer_radius = 0.118
	rim.mesh = rim_mesh
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.55, 0.58, 0.62)
	rim.material_override = rim_mat
	rim.position = Vector3(dial_x, 0.0, 0.062)
	rim.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(rim)

	var tick_step := _dial_max / float(DIAL_TICK_COUNT)
	for i in range(DIAL_TICK_COUNT + 1):
		var value := tick_step * float(i)
		var ratio := value / _dial_max
		var angle := deg_to_rad(DIAL_START_DEG + _dial_sweep * ratio)
		var is_major := i % 3 == 0
		var tick := MeshInstance3D.new()
		tick.name = "Tick%d" % i
		var tick_mesh := BoxMesh.new()
		tick_mesh.size = Vector3(0.004, 0.016 if is_major else 0.010, 0.003)
		tick.mesh = tick_mesh
		var tick_mat := StandardMaterial3D.new()
		tick_mat.albedo_color = Color(0.78, 0.82, 0.88) if is_major else Color(0.45, 0.48, 0.52)
		tick.material_override = tick_mat
		tick.position = Vector3(dial_x + sin(angle) * 0.100, cos(angle) * 0.100, 0.064)
		tick.rotation.z = -angle
		tick.layers = COCKPIT_RENDER_LAYER
		cluster.add_child(tick)

		if is_major:
			var number := Label3D.new()
			number.name = "DialNumber%d" % i
			number.text = str(int(value))
			number.font_size = 28
			number.pixel_size = 0.00060
			number.modulate = Color(0.82, 0.86, 0.92)
			number.position = Vector3(dial_x + sin(angle) * 0.070, cos(angle) * 0.070, 0.066)
			number.layers = COCKPIT_RENDER_LAYER
			cluster.add_child(number)

	var unit := Label3D.new()
	unit.name = "DialUnit"
	unit.text = "km/h"
	unit.font_size = 24
	unit.pixel_size = 0.00060
	unit.modulate = Color(0.55, 0.60, 0.66)
	unit.position = Vector3(dial_x, -0.082, 0.066)
	unit.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(unit)

	_needle_pivot = Node3D.new()
	_needle_pivot.name = "NeedlePivot"
	_needle_pivot.position = Vector3(dial_x, 0.0, 0.070)
	cluster.add_child(_needle_pivot)

	var needle := MeshInstance3D.new()
	needle.name = "Needle"
	var needle_mesh := BoxMesh.new()
	needle_mesh.size = Vector3(0.004, 0.095, 0.002)
	needle.mesh = needle_mesh
	var needle_mat := StandardMaterial3D.new()
	needle_mat.albedo_color = Color(0.95, 0.33, 0.20)
	needle.material_override = needle_mat
	needle.position = Vector3(0.0, 0.031, 0.0)
	needle.layers = COCKPIT_RENDER_LAYER
	_needle_pivot.add_child(needle)

	var cap := MeshInstance3D.new()
	cap.name = "NeedleCap"
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.014
	cap_mesh.bottom_radius = 0.014
	cap_mesh.height = 0.006
	cap.mesh = cap_mesh
	cap.material_override = rim_mat
	cap.position = Vector3(0.0, 0.0, 0.004)
	cap.rotation.x = deg_to_rad(90.0)
	cap.layers = COCKPIT_RENDER_LAYER
	_needle_pivot.add_child(cap)

	# 右侧数字信息屏
	var screen := MeshInstance3D.new()
	screen.name = "InfoScreen"
	var screen_mesh := BoxMesh.new()
	screen_mesh.size = Vector3(0.25, 0.22, 0.006)
	screen.mesh = screen_mesh
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.02, 0.03, 0.05)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.04, 0.10, 0.14)
	screen_mat.emission_energy_multiplier = 0.6
	screen.material_override = screen_mat
	screen.position = Vector3(0.155, 0.0, 0.054)
	screen.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(screen)

	_digital_speed = Label3D.new()
	_digital_speed.name = "DigitalSpeed"
	_digital_speed.font_size = 42
	_digital_speed.pixel_size = 0.00060
	_digital_speed.modulate = Color(0.62, 0.95, 1.0)
	_digital_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_digital_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_digital_speed.position = Vector3(0.155, 0.060, 0.060)
	_digital_speed.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(_digital_speed)

	_digital_info = Label3D.new()
	_digital_info.name = "DigitalInfo"
	_digital_info.font_size = 26
	_digital_info.pixel_size = 0.00060
	_digital_info.modulate = Color(0.80, 0.86, 0.92)
	_digital_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_digital_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_digital_info.position = Vector3(0.155, -0.055, 0.060)
	_digital_info.layers = COCKPIT_RENDER_LAYER
	cluster.add_child(_digital_info)

func _build_mirrors() -> void:
	var vp_conf: Array = ConfigManager.get_value("camera", "mirror_viewport_size", [256, 144])
	var vp_w: int = vp_conf[0]
	var vp_h: int = vp_conf[1]
	var mirror_fov: float = ConfigManager.get_value("camera", "mirror_fov", 75.0)
	var mirror_near: float = ConfigManager.get_value("camera", "mirror_near", 0.05)
	_mirror_camera_local = _get_vector3_config(
		"camera", "mirror_camera_local_position", Vector3(1.05, 0.05, -0.98)
	)
	_mirror_look_local = _get_vector3_config(
		"camera", "mirror_look_local_offset", Vector3(2.0, -0.5, 6.0)
	)

	var shell_mat := StandardMaterial3D.new()
	shell_mat.albedo_color = Color(0.16, 0.17, 0.19)

	for side in [-1.0, 1.0]:
		var side_name := "Left" if side < 0.0 else "Right"

		var shell := MeshInstance3D.new()
		shell.name = "MirrorShell_" + side_name
		var shell_mesh := BoxMesh.new()
		shell_mesh.size = Vector3(0.30, 0.14, 0.06)
		shell.mesh = shell_mesh
		shell.material_override = shell_mat
		shell.position = Vector3(side * 1.02, -0.16, -1.00)
		shell.layers = COCKPIT_RENDER_LAYER
		_interior.add_child(shell)

		var stalk := MeshInstance3D.new()
		stalk.name = "MirrorStalk_" + side_name
		var stalk_mesh := BoxMesh.new()
		stalk_mesh.size = Vector3(0.12, 0.02, 0.02)
		stalk.mesh = stalk_mesh
		stalk.material_override = shell_mat
		stalk.position = Vector3(side * 0.96, -0.17, -1.00)
		stalk.layers = COCKPIT_RENDER_LAYER
		_interior.add_child(stalk)

		# 副视口共享主世界；相机位姿每帧从车辆坐标同步，确保画面持续反映真实后方景象
		var vp := SubViewport.new()
		vp.name = "MirrorView_" + side_name
		vp.size = Vector2i(vp_w, vp_h)
		vp.transparent_bg = false
		vp.world_3d = get_world_3d()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_interior.add_child(vp)
		_mirror_vps.append(vp)

		var view_cam := Camera3D.new()
		view_cam.name = "MirrorCam_" + side_name
		view_cam.fov = mirror_fov
		view_cam.near = mirror_near
		view_cam.cull_mask = WORLD_RENDER_LAYER | BODY_RENDER_LAYER
		vp.add_child(view_cam)
		view_cam.make_current()
		_mirror_cameras.append(view_cam)
		_mirror_sides.append(side)

		var glass := MeshInstance3D.new()
		glass.name = "MirrorGlass_" + side_name
		var glass_mesh := QuadMesh.new()
		glass_mesh.size = Vector2(0.24, 0.11)
		glass.mesh = glass_mesh
		var glass_mat := StandardMaterial3D.new()
		glass_mat.albedo_texture = vp.get_texture()
		glass_mat.uv1_scale = Vector3(-1.0, 1.0, 1.0)
		glass_mat.uv1_offset = Vector3(1.0, 0.0, 0.0)
		glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glass.material_override = glass_mat
		glass.position = Vector3(side * 1.02, -0.16, -0.965)
		glass.layers = COCKPIT_RENDER_LAYER
		_interior.add_child(glass)

	_build_center_mirror()

func _build_center_mirror() -> void:
	var vp_conf: Array = ConfigManager.get_value("camera", "center_mirror_viewport_size", [320, 92])
	_center_camera_local = _get_vector3_config(
		"camera", "center_mirror_camera_local_position", Vector3(0.0, 0.52, -1.02)
	)
	_center_look_local = _get_vector3_config(
		"camera", "center_mirror_look_local_offset", Vector3(0.0, -0.06, 6.0)
	)

	var mount_mat := StandardMaterial3D.new()
	mount_mat.albedo_color = Color(0.12, 0.13, 0.15)

	var frame := MeshInstance3D.new()
	frame.name = "CenterMirrorFrame"
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(0.25, 0.082, 0.022)
	frame.mesh = frame_mesh
	frame.material_override = mount_mat
	frame.position = Vector3(0.0, 0.52, -1.02)
	frame.rotation.x = deg_to_rad(-8.0)
	frame.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(frame)

	var stem := MeshInstance3D.new()
	stem.name = "CenterMirrorStem"
	var stem_mesh := BoxMesh.new()
	stem_mesh.size = Vector3(0.018, 0.14, 0.018)
	stem.mesh = stem_mesh
	stem.material_override = mount_mat
	stem.position = Vector3(0.0, 0.625, -1.03)
	stem.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(stem)

	var vp := SubViewport.new()
	vp.name = "CenterMirrorView"
	vp.size = Vector2i(vp_conf[0], vp_conf[1])
	vp.transparent_bg = false
	vp.world_3d = get_world_3d()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_interior.add_child(vp)
	_mirror_vps.append(vp)

	_center_mirror_camera = Camera3D.new()
	_center_mirror_camera.name = "CenterMirrorCam"
	_center_mirror_camera.fov = float(ConfigManager.get_value("camera", "mirror_fov", 75.0))
	_center_mirror_camera.near = float(ConfigManager.get_value("camera", "mirror_near", 0.05))
	_center_mirror_camera.cull_mask = WORLD_RENDER_LAYER | BODY_RENDER_LAYER
	vp.add_child(_center_mirror_camera)
	_center_mirror_camera.make_current()

	var glass := MeshInstance3D.new()
	glass.name = "CenterMirrorGlass"
	var glass_mesh := QuadMesh.new()
	glass_mesh.size = Vector2(0.23, 0.066)
	glass.mesh = glass_mesh
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_texture = vp.get_texture()
	glass_mat.uv1_scale = Vector3(-1.0, 1.0, 1.0)
	glass_mat.uv1_offset = Vector3(1.0, 0.0, 0.0)
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.material_override = glass_mat
	glass.position = Vector3(0.0, 0.52, -1.006)
	glass.rotation.x = deg_to_rad(-8.0)
	glass.layers = COCKPIT_RENDER_LAYER
	_interior.add_child(glass)

func _sync_mirror_cameras() -> void:
	if _vehicle == null:
		return

	for i in range(_mirror_cameras.size()):
		var side := _mirror_sides[i]
		var local_position := Vector3(
			_mirror_camera_local.x * side,
			_mirror_camera_local.y,
			_mirror_camera_local.z
		)
		var local_target := local_position + Vector3(
			_mirror_look_local.x * side,
			_mirror_look_local.y,
			_mirror_look_local.z
		)
		var view_cam := _mirror_cameras[i]
		view_cam.global_position = _vehicle.to_global(local_position)
		view_cam.look_at(_vehicle.to_global(local_target), Vector3.UP)

	if _center_mirror_camera != null:
		_center_mirror_camera.global_position = _vehicle.to_global(_center_camera_local)
		_center_mirror_camera.look_at(
			_vehicle.to_global(_center_camera_local + _center_look_local), Vector3.UP
		)

func _get_vector3_config(section: String, key: String, fallback: Vector3) -> Vector3:
	var value: Array = ConfigManager.get_value(section, key, [fallback.x, fallback.y, fallback.z])
	return Vector3(value[0], value[1], value[2]) * _cockpit_scale
