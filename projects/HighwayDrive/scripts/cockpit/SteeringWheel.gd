class_name SteeringWheel
extends CockpitPart
## 方向盘：正对驾驶员，盘面朝上后方倾斜；转向柱把方向盘连回仪表台，避免悬空。
##
## 转向时轮体绕自身轴线转动（rotation.y），盘面朝向由 rig 的 rotation.x 固定。
## 两者分属不同节点：rig 只管倾角，wheel group 只管转角，两者互不干扰。

var _wheel_group: Node3D

func _build() -> void:
	var wheel_pos := CockpitConfig.vec3(
		"cockpit", "steering_position", CarDimensions.WHEEL_POS
	)
	var wheel_tilt := deg_to_rad(CockpitConfig.number(
		"cockpit", "steering_tilt_deg", CarDimensions.WHEEL_TILT_DEG
	))

	var wheel_rig := Node3D.new()
	wheel_rig.name = "SteeringRig"
	wheel_rig.position = wheel_pos
	wheel_rig.rotation.x = wheel_tilt
	add_child(wheel_rig)

	_wheel_group = Node3D.new()
	_wheel_group.name = "SteeringWheelGroup"
	wheel_rig.add_child(_wheel_group)

	# 材质统一从车身层的内饰材质库取（scripts/car/CarPart.gd 的 INTERIOR_* 体系），
	# 方向盘才算和仪表台 / 门板 / 座椅属于"同一套内饰"。
	# 本文件原先自带一套浅灰硬编码色（辐条轮毂读成"灰几何体 / 木板"），
	# 与已重做的深炭灰内饰完全不搭 —— 那是整车内饰唯一还在自说自话的一套色。
	# 轮圈取内饰基色（炭灰哑光），辐条与轮毂取更深一档的哑光软包深灰：
	# 三段靠"同一色系里深浅两档"分开，读得出三辐结构，又不塌成黑洞。
	var rim_mat := CarPart.trim_material()    # 轮圈：内饰基色炭灰
	var spoke_mat := CarPart.pad_material()   # 辐条 / 轮毂：更深的哑光深灰

	var wheel := MeshInstance3D.new()
	wheel.name = "SteeringWheel"
	var wheel_mesh := TorusMesh.new()
	wheel_mesh.inner_radius = CockpitDimensions.WHEEL_INNER_R
	wheel_mesh.outer_radius = CockpitDimensions.WHEEL_OUTER_R
	wheel.mesh = wheel_mesh
	wheel.material_override = rim_mat
	wheel.layers = CarDimensions.COCKPIT_RENDER_LAYER
	_wheel_group.add_child(wheel)

	# 轮辐：左右各一根 + 下方一根
	for spoke_angle: float in CockpitDimensions.SPOKE_ANGLES:
		var spoke := MeshInstance3D.new()
		spoke.name = "WheelSpoke"
		var spoke_mesh := BoxMesh.new()
		if is_equal_approx(spoke_angle, 90.0):
			spoke_mesh.size = CockpitDimensions.SPOKE_LOWER_SIZE
		else:
			spoke_mesh.size = Vector3(
				CockpitDimensions.SPOKE_LEN,
				CockpitDimensions.SPOKE_WIDTH,
				CockpitDimensions.SPOKE_DEPTH
			)
		spoke.mesh = spoke_mesh
		spoke.material_override = spoke_mat
		spoke.rotation.z = deg_to_rad(spoke_angle)
		var dir := Vector3(sin(deg_to_rad(spoke_angle)), cos(deg_to_rad(spoke_angle)), 0.0)
		spoke.position = dir * CockpitDimensions.SPOKE_RADIUS
		spoke.layers = CarDimensions.COCKPIT_RENDER_LAYER
		_wheel_group.add_child(spoke)

	var hub := MeshInstance3D.new()
	hub.name = "WheelHub"
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = CockpitDimensions.HUB_R
	hub_mesh.bottom_radius = CockpitDimensions.HUB_R
	hub_mesh.height = CockpitDimensions.HUB_H
	hub.mesh = hub_mesh
	hub.material_override = spoke_mat
	hub.layers = CarDimensions.COCKPIT_RENDER_LAYER
	_wheel_group.add_child(hub)

	# 转向柱：沿盘面轴线向台面方向延伸，末端藏进仪表台。
	# 柱体不是轮组的子节点——它连的是仪表台，不是方向盘，
	# 方向盘转动时柱体不该跟着转。
	var column := MeshInstance3D.new()
	column.name = "SteeringColumn"
	var col_mesh := CylinderMesh.new()
	col_mesh.top_radius = CockpitDimensions.COLUMN_TOP_R
	col_mesh.bottom_radius = CockpitDimensions.COLUMN_BOTTOM_R
	col_mesh.height = CockpitDimensions.COLUMN_H
	column.mesh = col_mesh
	var col_mat := StandardMaterial3D.new()
	col_mat.albedo_color = CockpitDimensions.COLUMN_COLOR
	column.material_override = col_mat
	# 轮轴方向（盘面法线）= 绕 X 转 tilt 后的局部 +Y
	var axis := Vector3(0.0, cos(wheel_tilt), sin(wheel_tilt))
	column.rotation.x = deg_to_rad(CockpitDimensions.COLUMN_TILT_DEG)
	column.position = wheel_pos - axis * CockpitDimensions.COLUMN_BACK_OFFSET
	column.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(column)

## 设置方向盘转角（弧度）。视觉上放大 6 倍，接近真实转向比。
func set_steer_angle(angle: float) -> void:
	if _wheel_group != null:
		_wheel_group.rotation.y = angle * 6.0
