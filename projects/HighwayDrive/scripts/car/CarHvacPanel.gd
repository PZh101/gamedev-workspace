class_name CarHvacPanel
extends CarPart
## 空调控制面板：面板底板 + 三个带刻度环的旋钮 + 一排按键。
##
## 与中控屏（CarCenterStack）共用同一个坐标系：两者都挂在 CONSOLE_SCREEN_CENTER 上、
## 都按 CONSOLE_SCREEN_TILT_DEG 倾斜，于是屏幕、旋钮、按键天然共面——
## 这正是"装在一起的一件产品"的前提。
##
## 面板底板用比旋钮暗一档的材质：面板一旦比旋钮亮，旋钮就从面板里"化掉"了。
## 旋钮必须比它所处的面更亮，才读得出这是个能转的控件。

# ---------------------------------------------------------------- 面板
## 面板底板 + 旋钮排 + 按键排
func _build_panel(root: Node3D) -> void:
	var hvac := MeshInstance3D.new()
	hvac.name = "HvacPanel"
	var hvac_mesh := BoxMesh.new()
	hvac_mesh.size = Vector3(0.190, 0.088, 0.004)
	hvac.mesh = hvac_mesh
	hvac.material_override = control_panel_material()
	hvac.position = Vector3(0.0, CarDimensions.CONSOLE_KNOB_V, 0.002)
	hvac.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(hvac)

	for i in range(CarDimensions.CONSOLE_KNOB_US.size()):
		_build_knob(root, "HvacKnob%d" % i,
			Vector3(CarDimensions.CONSOLE_KNOB_US[i], CarDimensions.CONSOLE_KNOB_V, 0.0))

	# 面板按键排：几颗小方键，纯装饰但极大提升"产品感"
	for i in range(4):
		var btn := MeshInstance3D.new()
		btn.name = "StackButton%d" % i
		var btn_mesh := BoxMesh.new()
		btn_mesh.size = Vector3(0.026, 0.012, 0.006)
		btn.mesh = btn_mesh
		btn.material_override = knob_cap_material()
		btn.position = Vector3(-0.072 + float(i) * 0.048,
			CarDimensions.CONSOLE_KNOB_V - 0.036, 0.004)
		btn.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(btn)

# ---------------------------------------------------------------- 旋钮
## 一个空调旋钮：本体 + 防滑棱 + 顶面高光 + 指示标记 + 刻度环 + 刻度线。
##
## 本体与顶面分开上色，是因为真车旋钮顶面被手指磨得发亮、侧面还是哑光；
## 防滑棱（滚花）是旋钮最显眼的识别特征；顶面那根指示指针则让旋钮
## "看得出能转、也读得出转到哪"——少了它，旋钮就只是一块圆饼。
func _build_knob(parent: Node3D, node_name: String, center: Vector3) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = center
	parent.add_child(root)
	var r := CarDimensions.CONSOLE_KNOB_R

	# 刻度底盘：比旋钮大一圈的浅盘。
	# 没有底盘时，刻度线是直接钉在面板上的几根外伸小刺，远看就是三只蜘蛛；
	# 真车旋钮是"一个圆盘底 + 一圈刻度 + 中间的旋钮"，底盘把刻度收进一个圆里，
	# 它立刻读成刻度盘而不是刺。这是旋钮像不像产品的一步。
	var dial := MeshInstance3D.new()
	dial.name = "KnobDial"
	var dial_mesh := CylinderMesh.new()
	dial_mesh.top_radius = r + 0.015
	dial_mesh.bottom_radius = r + 0.015
	dial_mesh.height = 0.004
	dial.mesh = dial_mesh
	dial.material_override = vent_bezel_material()
	dial.position = Vector3(0.0, 0.0, 0.005)
	dial.rotation.x = deg_to_rad(90.0)
	dial.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(dial)

	var body := MeshInstance3D.new()
	body.name = "KnobBody"
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = r
	body_mesh.bottom_radius = r + 0.002
	body_mesh.height = 0.020
	body.mesh = body_mesh
	body.material_override = knob_material()
	body.position = Vector3(0.0, 0.0, 0.016)
	body.rotation.x = deg_to_rad(90.0)
	body.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(body)

	# 防滑棱：侧壁一圈细竖棱（滚花）
	for i in range(14):
		var rib := MeshInstance3D.new()
		rib.name = "KnobRib%d" % i
		var rib_mesh := BoxMesh.new()
		rib_mesh.size = Vector3(0.0022, 0.0035, 0.013)
		rib.mesh = rib_mesh
		rib.material_override = knob_cap_material()
		var ra := TAU * float(i) / 14.0
		rib.position = Vector3(sin(ra) * (r + 0.001), cos(ra) * (r + 0.001), 0.016)
		rib.rotation.z = -ra
		rib.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(rib)

	# 顶面高光：直径小一号的浅色圆片
	var cap := MeshInstance3D.new()
	cap.name = "KnobCap"
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = r - 0.006
	cap_mesh.bottom_radius = r - 0.006
	cap_mesh.height = 0.004
	cap.mesh = cap_mesh
	cap.material_override = knob_cap_material()
	cap.position = Vector3(0.0, 0.0, 0.027)
	cap.rotation.x = deg_to_rad(90.0)
	cap.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(cap)

	# 指示标记：顶面一根亮色指针，指向当前档位
	var mark := MeshInstance3D.new()
	mark.name = "KnobPointer"
	var mark_mesh := BoxMesh.new()
	mark_mesh.size = Vector3(0.0035, 0.012, 0.0025)
	mark.mesh = mark_mesh
	mark.material_override = metal_trim_material()
	mark.position = Vector3(0.0, r - 0.011, 0.0295)
	mark.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(mark)

	# 刻度环：旋钮外圈一圈细金属环
	var ring := MeshInstance3D.new()
	ring.name = "KnobScaleRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = r + 0.003
	ring_mesh.outer_radius = r + 0.006
	ring_mesh.rings = 20
	ring_mesh.ring_segments = 6
	ring.mesh = ring_mesh
	ring.material_override = metal_trim_material()
	ring.position = Vector3(0.0, 0.0, 0.008)
	ring.rotation.x = deg_to_rad(90.0)
	ring.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(ring)

	# 刻度线：环外一圈短针脚，指示旋钮的量程
	for i in range(8):
		var tick := MeshInstance3D.new()
		tick.name = "KnobTick%d" % i
		var tick_mesh := BoxMesh.new()
		tick_mesh.size = Vector3(0.0022, 0.005, 0.0025)
		tick.mesh = tick_mesh
		tick.material_override = metal_trim_material()
		var a := TAU * float(i) / 8.0
		tick.position = Vector3(sin(a) * (r + 0.009), cos(a) * (r + 0.009), 0.008)
		tick.rotation.z = -a
		tick.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(tick)

# ---------------------------------------------------------------- 装配
## 由 CarBody 调用：装配本部件。
func build(scale: float = 1.0) -> void:
	var root := Node3D.new()
	root.name = "HvacPanel"
	root.position = CarDimensions.CONSOLE_SCREEN_CENTER
	root.rotation.x = deg_to_rad(CarDimensions.CONSOLE_SCREEN_TILT_DEG)
	add_child(root)
	_build_panel(root)
