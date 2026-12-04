extends Node3D

const SIGN_CSV_PATH := "res://config/location_names.csv"

var _curve: Curve3D
var _baked_points: PackedVector3Array = PackedVector3Array()
var _road_width: float = 12.0

func generate() -> void:
	_road_width = ConfigManager.get_value("road", "width", 12.0)
	var sample_count: int = ConfigManager.get_value("road", "sample_count", 400)
	var amp: float = ConfigManager.get_value("road", "curvature_amplitude", 0.02)
	var radius := float(ConfigManager.get_value("road", "radius", 400.0))

	_curve = Curve3D.new()
	for i in range(sample_count):
		var theta := TAU * float(i) / float(sample_count)
		var r := radius * (1.0 + amp * sin(3.0 * theta))
		_curve.add_point(Vector3(r * cos(theta), 0.0, r * sin(theta)))

	_curve.bake_interval = 3.0
	_baked_points = _curve.get_baked_points()
	_build_ground()
	_build_road_mesh()
	_build_road_markings()
	_build_trees()
	_build_road_signs()
	DebugLogger.log_msg("道路生成完成，采样点 %d 个" % _baked_points.size())

func get_road_width() -> float:
	return _road_width

func get_start_point() -> Vector3:
	if _baked_points.is_empty():
		return Vector3.ZERO
	return _baked_points[0]

func get_start_yaw() -> float:
	if _baked_points.size() < 2:
		return 0.0
	var tangent := (_baked_points[1] - _baked_points[0]).normalized()
	return atan2(tangent.x, -tangent.z)

func sample_road(world_pos: Vector3) -> Dictionary:
	var n := _baked_points.size()
	if n == 0:
		return {"point": Vector3.ZERO, "tangent": Vector3.FORWARD, "normal": Vector3.RIGHT, "lateral": 0.0}

	var best_i := 0
	var best_dist := INF
	for i in range(n):
		var d := _baked_points[i].distance_squared_to(world_pos)
		if d < best_dist:
			best_dist = d
			best_i = i

	var f := _frame_at(best_i)
	var p: Vector3 = f["point"]
	var normal: Vector3 = f["normal"]
	return {
		"point": p,
		"tangent": f["tangent"],
		"normal": normal,
		"lateral": (world_pos - p).dot(normal),
	}

func _total_length() -> float:
	var total := 0.0
	var n := _baked_points.size()
	for i in range(n):
		total += _baked_points[i].distance_to(_baked_points[(i + 1) % n])
	return total

func _frame_at(i: int) -> Dictionary:
	var n := _baked_points.size()
	var idx := i % n
	var p: Vector3 = _baked_points[idx]
	var prev: Vector3 = _baked_points[(idx - 1 + n) % n]
	var next: Vector3 = _baked_points[(idx + 1) % n]
	var tangent := (next - prev).normalized()
	var normal := Vector3(-tangent.z, 0.0, tangent.x)
	return {"point": p, "tangent": tangent, "normal": normal}

func _make_xform(p: Vector3, tangent: Vector3, y: float) -> Transform3D:
	var yaw := atan2(tangent.x, -tangent.z)
	return Transform3D(Basis(Vector3.UP, -yaw), p + Vector3(0.0, y, 0.0))

func _add_multimesh(node_name: String, mesh: Mesh, mat: StandardMaterial3D, xforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in range(xforms.size()):
		mm.set_instance_transform(k, xforms[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)

func _build_road_mesh() -> void:
	var n := _baked_points.size()
	if n < 3:
		return

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := _road_width * 0.5

	for i in range(n):
		var f := _frame_at(i)
		var p: Vector3 = f["point"]
		var normal: Vector3 = f["normal"]
		vertices.append(p + normal * half)
		vertices.append(p - normal * half)
		var v := float(i) * 0.08
		uvs.append(Vector2(0.0, v))
		uvs.append(Vector2(1.0, v))
		var ni := (i + 1) % n
		var a := i * 2
		var b := i * 2 + 1
		var c := ni * 2
		var d := ni * 2 + 1
		indices.append(a)
		indices.append(c)
		indices.append(b)
		indices.append(b)
		indices.append(c)
		indices.append(d)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.40, 0.41, 0.43)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)

	var road := MeshInstance3D.new()
	road.name = "RoadMesh"
	road.mesh = mesh
	add_child(road)

func _build_road_markings() -> void:
	var n := _baked_points.size()
	if n < 3:
		return

	var half := _road_width * 0.5
	var avg_step := _total_length() / float(n)
	var dash_step := maxi(1, int(round(ConfigManager.get_value("road", "marker_spacing", 9.0) / avg_step)))
	var edge_step := maxi(1, int(round(3.0 / avg_step)))
	var edge_len := avg_step * float(edge_step) + 0.12

	var xforms: Array[Transform3D] = []

	var i := 0
	while i < n:
		var f := _frame_at(i)
		var p: Vector3 = f["point"]
		var tangent: Vector3 = f["tangent"]
		var normal: Vector3 = f["normal"]
		var edge_offset := half - 0.12
		xforms.append(_make_xform(p + normal * edge_offset, tangent, 0.02))
		xforms.append(_make_xform(p - normal * edge_offset, tangent, 0.02))
		if i % dash_step == 0:
			xforms.append(_make_xform(p, tangent, 0.02))
		i += edge_step

	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(0.16, 0.02, edge_len)
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.93, 0.93, 0.90)
	_add_multimesh("RoadMarkings", line_mesh, line_mat, xforms)

func _build_trees() -> void:
	var n := _baked_points.size()
	if n < 3:
		return

	var half := _road_width * 0.5
	var avg_step := _total_length() / float(n)
	var step := maxi(1, int(round(ConfigManager.get_value("road", "tree_spacing", 25.0) / avg_step)))

	var trunk_xforms: Array[Transform3D] = []
	var crown_xforms: Array[Transform3D] = []
	var i := 0
	while i < n:
		var f := _frame_at(i)
		for side in [-1.0, 1.0]:
			var base: Vector3 = f["point"] + f["normal"] * (side * (half + 3.0))
			trunk_xforms.append(Transform3D(Basis(), base + Vector3(0.0, 0.6, 0.0)))
			crown_xforms.append(Transform3D(Basis(), base + Vector3(0.0, 2.3, 0.0)))
		i += step

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.20
	trunk_mesh.height = 1.2
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.36, 0.26, 0.18)
	_add_multimesh("TreeTrunks", trunk_mesh, trunk_mat, trunk_xforms)

	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.0
	crown_mesh.bottom_radius = 1.0
	crown_mesh.height = 2.2
	var crown_mat := StandardMaterial3D.new()
	crown_mat.albedo_color = Color(0.18, 0.42, 0.20)
	_add_multimesh("TreeCrowns", crown_mesh, crown_mat, crown_xforms)

func _build_road_signs() -> void:
	var n := _baked_points.size()
	if n < 3:
		return

	var spacing: float = float(ConfigManager.get_value("road_sign", "spacing", 180.0))
	var count := maxi(1, int(round(_total_length() / spacing)))
	var labels := _compose_sign_labels(count)
	if labels.is_empty():
		push_warning("RoadSystem: 路牌名称不足，已跳过路牌生成")
		return

	var half := _road_width * 0.5
	var offset := half + float(ConfigManager.get_value("road_sign", "lateral_offset", 2.5))
	var panel_w := float(ConfigManager.get_value("road_sign", "panel_width", 3.2))
	var panel_h := float(ConfigManager.get_value("road_sign", "panel_height", 1.6))
	var panel_y := float(ConfigManager.get_value("road_sign", "panel_center_height", 3.3))

	var sign_count := labels.size()
	for k in range(sign_count):
		var idx := int(float(k) * float(n) / float(sign_count)) % n
		var f := _frame_at(idx)
		var p: Vector3 = f["point"]
		var tangent: Vector3 = f["tangent"]
		var normal: Vector3 = f["normal"]
		var z_axis := -tangent
		var x_axis := Vector3.UP.cross(z_axis).normalized()
		var basis := Basis(x_axis, Vector3.UP, z_axis)
		var center := p + normal * offset + Vector3(0.0, panel_y, 0.0)
		_create_sign(labels[k], basis, center, panel_w, panel_h, panel_y)

	DebugLogger.log_msg("路牌生成完成，共 %d 个" % sign_count)

func _compose_sign_labels(count: int) -> Array[String]:
	var labels: Array[String] = []
	var names := _load_location_names()
	if names.is_empty():
		return labels

	var suffixes: Array = ConfigManager.get_value(
		"road_sign", "suffixes", ["乡", "镇", "县", "区", "市", "省", "直辖市", "地区"]
	)
	var combos: Array[String] = []
	for base_name in names:
		for suffix in suffixes:
			combos.append(base_name + str(suffix))
	combos.shuffle()

	var take := mini(count, combos.size())
	for i in range(take):
		labels.append(combos[i])
	return labels

func _load_location_names() -> Array[String]:
	var names: Array[String] = []
	if not FileAccess.file_exists(SIGN_CSV_PATH):
		push_warning("RoadSystem: 找不到地名文件 %s" % SIGN_CSV_PATH)
		return names

	var file := FileAccess.open(SIGN_CSV_PATH, FileAccess.READ)
	if file == null:
		return names

	var is_first := true
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		var value := row[0].strip_edges()
		if is_first:
			is_first = false
			if value.to_lower() == "name":
				continue
		if value.is_empty() or names.has(value):
			continue
		names.append(value)
	file.close()
	return names

func _create_sign(text: String, basis: Basis, center: Vector3, panel_w: float, panel_h: float, panel_y: float) -> void:
	var root := Node3D.new()
	root.name = "RoadSign"
	root.transform = Transform3D(basis, center)
	add_child(root)

	var frame := MeshInstance3D.new()
	frame.name = "SignFrame"
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(panel_w + 0.5, panel_h + 0.5, 0.08)
	frame.mesh = frame_mesh
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.95, 0.96, 0.94)
	frame.material_override = frame_mat
	root.add_child(frame)

	var panel := MeshInstance3D.new()
	panel.name = "SignPanel"
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(panel_w, panel_h, 0.10)
	panel.mesh = panel_mesh
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.02, 0.37, 0.22)
	panel.material_override = panel_mat
	panel.position = Vector3(0.0, 0.0, 0.02)
	root.add_child(panel)

	var label := Label3D.new()
	label.name = "SignText"
	label.text = text
	# font_size 决定文字纹理分辨率：字号大 + pixel_size 小 = 同等显示尺寸下更清晰
	# 字高 2m：为 410 km/h 等比放大（真实高速 0.6m 字服务 120 km/h）
	label.font_size = 400
	label.pixel_size = 0.005
	label.modulate = Color(0.97, 0.98, 0.95)
	label.outline_size = 32
	label.outline_modulate = Color(0.02, 0.26, 0.15)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = Vector3(0.0, 0.0, 0.09)
	root.add_child(label)

	var pole_height := panel_y - panel_h * 0.5
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.16
	pole_mesh.bottom_radius = 0.20
	pole_mesh.height = pole_height
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.46, 0.48, 0.51)
	for side in [-1.0, 1.0]:
		var pole := MeshInstance3D.new()
		pole.name = "SignPole"
		pole.mesh = pole_mesh
		pole.material_override = pole_mat
		pole.position = Vector3(side * panel_w * 0.36, -(panel_y + panel_h * 0.5) * 0.5, 0.0)
		root.add_child(pole)

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(
		float(ConfigManager.get_value("road", "ground_size", 2400.0)),
		float(ConfigManager.get_value("road", "ground_size", 2400.0))
	)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.48, 0.28)
	ground.material_override = mat
	ground.position.y = -0.05
	add_child(ground)
