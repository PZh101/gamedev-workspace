extends Node3D

## 世界分帧生成进度（0~1）与当前阶段文字，Main 的载入页订阅此信号
signal generation_progress(ratio: float, stage: String)

const SIGN_CSV_PATH := "res://config/location_names.csv"
const TerrainSystemScript := preload("res://scripts/TerrainSystem.gd")
const ScenicRouteScript := preload("res://scripts/ScenicRoute.gd")

# 树木/灌木/岩石的外观规格（占位几何体拼装，形状与色板集中在配置外的常量表）
# trunk: [顶半径, 底半径, 高]；crown.shape: cone/sphere/column
const TREE_SPECS := {
	"pine": {
		"trunk": [0.12, 0.20, 1.5],
		"crown": {"shape": "cone", "bottom_radius": 1.2, "height": 3.6, "y": 2.6,
			"colors": [[0.12, 0.34, 0.17], [0.09, 0.30, 0.15], [0.19, 0.42, 0.19]]},
	},
	"broadleaf": {
		"trunk": [0.15, 0.24, 1.7],
		"crown": {"shape": "sphere", "radius": 1.5, "height": 2.6, "y": 2.9,
			"colors": [[0.24, 0.48, 0.20], [0.35, 0.55, 0.22], [0.16, 0.42, 0.24]]},
	},
	"poplar": {
		"trunk": [0.10, 0.16, 1.2],
		"crown": {"shape": "column", "top_radius": 0.30, "bottom_radius": 0.55, "height": 4.6, "y": 3.3,
			"colors": [[0.16, 0.38, 0.18], [0.22, 0.45, 0.21]]},
	},
	"bush": {
		"trunk": null,
		"crown": {"shape": "sphere", "radius": 0.9, "height": 1.3, "y": 0.55,
			"colors": [[0.30, 0.52, 0.24], [0.26, 0.46, 0.20], [0.38, 0.55, 0.25]]},
	},
	"rock": {
		"trunk": null,
		"crown": {"shape": "sphere", "radius": 1.0, "height": 0.8, "y": 0.3,
			"colors": [[0.44, 0.43, 0.41], [0.38, 0.37, 0.36]]},
	},
}

const TRUNK_COLOR := Color(0.36, 0.26, 0.18)
const TUFT_COLORS := [[0.28, 0.50, 0.22], [0.38, 0.55, 0.20], [0.22, 0.44, 0.26]]
const FLOWER_COLORS := [
	[0.95, 0.95, 0.92], [0.92, 0.82, 0.20], [0.85, 0.30, 0.25], [0.60, 0.40, 0.75]
]

var _curve: Curve3D
var _baked_points: PackedVector3Array = PackedVector3Array()
var _road_width: float = 12.0
var _terrain  # TerrainSystem 实例（在 _build_ground 中创建）
var _route  # ScenicRoute 实例（按里程分段的风景带，纯数据模块）
var _last_sample_idx := -1  # sample_road 最近命中的路点索引（窗口化查询缓存）

func generate() -> void:
	_road_width = ConfigManager.get_value("road", "width", 12.0)
	var sample_count: int = ConfigManager.get_value("road", "sample_count", 400)
	var amp: float = ConfigManager.get_value("road", "curvature_amplitude", 0.02)
	var radius := float(ConfigManager.get_value("road", "radius", 400.0))

	_curve = Curve3D.new()
	var elev_y := _road_elevation_profile(sample_count)
	for i in range(sample_count):
		var theta := TAU * float(i) / float(sample_count)
		var r := radius * (1.0 + amp * sin(3.0 * theta))
		_curve.add_point(Vector3(r * cos(theta), elev_y[i], r * sin(theta)))

	_curve.bake_interval = 3.0
	_baked_points = _curve.get_baked_points()
	_last_sample_idx = -1
	_setup_route()
	_set_progress(0.05, "规划路线")
	# 分帧生成：把地形、植被、地标等重活摊到多帧，避免进入关卡时一帧冻结
	await _build_ground()
	_set_progress(0.75, "地形完成")
	await get_tree().process_frame
	_build_road_mesh()
	_build_road_markings()
	_set_progress(0.82, "铺设路面")
	await get_tree().process_frame
	_build_trees()
	_set_progress(0.88, "栽种树林")
	await get_tree().process_frame
	_build_scatter()
	_set_progress(0.93, "散布花草")
	await get_tree().process_frame
	_build_landmarks()
	_build_bridges()
	_build_road_signs()
	_set_progress(0.98, "安置地标")
	await get_tree().process_frame
	_set_progress(1.0, "即将进入")
	DebugLogger.log_msg("道路生成完成，采样点 %d 个" % _baked_points.size())

func _set_progress(ratio: float, stage: String) -> void:
	generation_progress.emit(clampf(ratio, 0.0, 1.0), stage)

## 地形进度（0~1）映射到总进度 0.08~0.75 区间
func _on_terrain_progress(ratio: float, stage: String) -> void:
	_set_progress(0.08 + ratio * 0.67, stage)

func _setup_route() -> void:
	_route = ScenicRouteScript.new()
	_route.setup(_total_length(), ConfigManager.get_section("scenic_route", {}))
	if _route.is_ready():
		DebugLogger.log_msg("沿路风景带：整圈 %.0fm，共 %d 段" % [
			_total_length(), _route.get_segments().size()])
	else:
		DebugLogger.log_msg("沿路风景带：未启用，使用原有全局植被")

func _route_ready() -> bool:
	return _route != null and _route.is_ready()

## 采样点索引对应的沿路里程（bake 后点位近似等距）
func _distance_at_index(i: int, n: int) -> float:
	return _total_length() * float(i) / float(n)

func get_scenery_label(distance: float) -> String:
	if not _route_ready():
		return ""
	return _route.label_at(distance)

func get_road_width() -> float:
	return _road_width

## 供 TerrainSystem 等模块读取道路采样点
func get_baked_points() -> PackedVector3Array:
	return _baked_points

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

	# 车辆沿闭环连续行驶，优先在上次命中点附近做窗口化查询（O(窗口) 而非 O(全量)）；
	# 窗口内离车仍很远（初始化/异常位移）时退回全量扫描兜底
	var best_i := 0
	var best_dist := INF
	if _last_sample_idx >= 0:
		var window := 96  # ±96 点 ≈ ±288m，远大于单帧位移（极速约 2m/帧）
		for k in range(-window, window + 1):
			var i := (_last_sample_idx + k + n) % n
			var d := _baked_points[i].distance_squared_to(world_pos)
			if d < best_dist:
				best_dist = d
				best_i = i
		if best_dist < 100.0 * 100.0:
			_last_sample_idx = best_i
			return _sample_result(best_i, world_pos)

	for i in range(n):
		var d := _baked_points[i].distance_squared_to(world_pos)
		if d < best_dist:
			best_dist = d
			best_i = i
	_last_sample_idx = best_i
	return _sample_result(best_i, world_pos)

func _sample_result(idx: int, world_pos: Vector3) -> Dictionary:
	var f := _frame_at(idx)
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

## 道路标线：与路面共用同一批采样点生成连续三角带。
## 旧实现用离散 BoxMesh 逐段拼接，弯道/坡道处必然留缝，远处还会被抗锯齿碎成点；
## 连续网格带跟随曲线与纵断面，天然闭合无缝，且单个 draw call。
func _build_road_markings() -> void:
	var n := _baked_points.size()
	if n < 3:
		return

	var half := _road_width * 0.5
	var avg_step := _total_length() / float(n)
	var dash_step := maxi(1, int(round(float(ConfigManager.get_value("road", "marker_spacing", 9.0)) / avg_step)))
	var line_width := float(ConfigManager.get_value("road", "edge_line_width", 0.22))
	var line_offset := float(ConfigManager.get_value("road", "edge_line_offset", 0.05))
	var inset := float(ConfigManager.get_value("road", "edge_line_inset", 0.20))
	var dash_width := float(ConfigManager.get_value("road", "dash_line_width", 0.16))

	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()

	# 两侧实线：闭环三角带，顶点直接取路面采样点（含高程），随弯道与坡度连续
	for side: float in [-1.0, 1.0]:
		var base := vertices.size()
		for i in range(n):
			var f := _frame_at(i)
			var p: Vector3 = f["point"]
			var normal: Vector3 = f["normal"]
			var center := p + normal * (side * (half - inset))
			center.y += line_offset
			vertices.append(center - normal * (line_width * 0.5))
			vertices.append(center + normal * (line_width * 0.5))
		for i in range(n):
			var a := base + i * 2
			var b := a + 1
			var ni := (i + 1) % n
			var c := base + ni * 2
			var d := c + 1
			indices.append(a); indices.append(c); indices.append(b)
			indices.append(b); indices.append(c); indices.append(d)

	# 中央车道虚线：每段本身是连续四边形，段与段之间才是设计上的间隔
	var i := 0
	while i < n:
		var f0 := _frame_at(i)
		var f1 := _frame_at((i + 1) % n)
		var base := vertices.size()
		for f in [f0, f1]:
			var p: Vector3 = f["point"]
			var normal: Vector3 = f["normal"]
			var center := p
			center.y += line_offset
			vertices.append(center - normal * (dash_width * 0.5))
			vertices.append(center + normal * (dash_width * 0.5))
		indices.append(base); indices.append(base + 2); indices.append(base + 1)
		indices.append(base + 1); indices.append(base + 2); indices.append(base + 3)
		i += dash_step

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.95, 0.92)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	mesh.surface_set_material(0, mat)

	var lines := MeshInstance3D.new()
	lines.name = "RoadMarkings"
	lines.mesh = mesh
	add_child(lines)

## 道路纵断面高程：整圈频率正弦波叠加（保证闭环连续），再做环形限坡夹逼
func _road_elevation_profile(count: int) -> PackedFloat32Array:
	var ys := PackedFloat32Array()
	ys.resize(count)
	if count < 2 or not bool(ConfigManager.get_value("road_elevation", "enabled", true)):
		return ys

	var waves: Array = ConfigManager.get_value("road_elevation", "waves",
		[[2, 10.0], [5, 6.0], [11, 2.5]])
	var max_grade := float(ConfigManager.get_value("road_elevation", "max_grade", 0.05))
	var radius := float(ConfigManager.get_value("road", "radius", 2000.0))
	var amp := float(ConfigManager.get_value("road", "curvature_amplitude", 0.005))

	# 控制点 xz 位置（用于限坡计算）
	var px := PackedFloat32Array()
	var pz := PackedFloat32Array()
	px.resize(count)
	pz.resize(count)
	for i in range(count):
		var theta := TAU * float(i) / float(count)
		var r := radius * (1.0 + amp * sin(3.0 * theta))
		px[i] = r * cos(theta)
		pz[i] = r * sin(theta)

	for wave in waves:
		var freq := maxi(1, int(wave[0]))
		var a := float(wave[1])
		for i in range(count):
			ys[i] += a * sin(TAU * float(freq) * float(i) / float(count))

	# 限坡收敛：环形多趟夹逼相邻控制点高差 ≤ max_grade * 段长
	for pass_i in range(8):
		for i in range(count):
			var j := (i + 1) % count
			var seg := Vector2(px[i], pz[i]).distance_to(Vector2(px[j], pz[j]))
			var max_dy := max_grade * seg
			var dy := ys[j] - ys[i]
			if dy > max_dy:
				ys[j] = ys[i] + max_dy
			elif dy < -max_dy:
				ys[j] = ys[i] - max_dy
	DebugLogger.log_msg("道路纵断面生成完成，最大坡度 %.0f%%" % (max_grade * 100.0))
	return ys

## 桥梁结构：路面与下方原始地形落差超阈值处，生成栏杆、侧梁与桥墩
func _build_bridges() -> void:
	if _terrain == null:
		return
	var n := _baked_points.size()
	if n < 3:
		return

	var half := _road_width * 0.5
	var avg_step := _total_length() / float(n)
	var threshold := float(ConfigManager.get_value("bridge", "height_threshold", 6.0))
	var pylon_every := maxi(1, int(round(float(ConfigManager.get_value("bridge", "pylon_spacing", 24.0)) / avg_step)))

	var rail_xforms: Array[Transform3D] = []
	var girder_xforms: Array[Transform3D] = []
	var pylon_xforms: Array[Transform3D] = []
	var bridge_len := 0.0
	var pylon_count := 0

	var i := 0
	while i < n:
		var p := _baked_points[i]
		# 桥位以地形系统的统一标记为准（仅跨河谷处），避免普通上坡被误判成大桥
		if not _terrain.is_bridge_at(p.x, p.z):
			i += 1
			continue
		var gap: float = maxf(p.y - float(_terrain.sample_wild_height(p)), 1.0)
		if gap > threshold:
			bridge_len += avg_step
			var f := _frame_at(i)
			for side: float in [-1.0, 1.0]:
				var edge: Vector3 = p + f["normal"] * (side * (half + 0.35))
				rail_xforms.append(_make_xform(edge, f["tangent"], 1.15))
				girder_xforms.append(_make_xform(edge, f["tangent"], -0.75))
			if i % pylon_every == 0:
				var height := maxf(gap - 0.5, 1.0)
				for side in [-0.5, 0.5]:
					var base: Vector3 = p + f["normal"] * (side * half)
					var basis := Basis.IDENTITY.scaled(Vector3(1.0, height, 1.0))
					pylon_xforms.append(Transform3D(basis,
						Vector3(base.x, p.y - 0.5 - height * 0.5, base.z)))
				pylon_count += 1
		i += 1

	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.72, 0.72, 0.70)
	var dark_concrete := StandardMaterial3D.new()
	dark_concrete.albedo_color = Color(0.55, 0.55, 0.54)

	if not rail_xforms.is_empty():
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.25, 1.2, avg_step * 1.15)
		_add_multimesh("BridgeRail", rail_mesh, concrete, rail_xforms)
	if not girder_xforms.is_empty():
		var girder_mesh := BoxMesh.new()
		girder_mesh.size = Vector3(0.6, 1.0, avg_step * 1.1)
		_add_multimesh("BridgeGirder", girder_mesh, dark_concrete, girder_xforms)
	if not pylon_xforms.is_empty():
		var pylon_mesh := CylinderMesh.new()
		pylon_mesh.top_radius = 1.1
		pylon_mesh.bottom_radius = 1.4
		pylon_mesh.height = 1.0
		_add_multimesh("BridgePylon", pylon_mesh, concrete, pylon_xforms)
	if bridge_len > 0.0:
		DebugLogger.log_msg("桥梁生成完成：总长 %.0fm，桥墩 %d 处" % [bridge_len, pylon_count])

func _build_trees() -> void:
	var n := _baked_points.size()
	if n < 3 or _terrain == null:
		return

	var half := _road_width * 0.5
	var avg_step := _total_length() / float(n)
	var step := maxi(1, int(round(ConfigManager.get_value("road", "tree_spacing", 25.0) / avg_step)))
	var rng := _make_rng(0)

	var base_skip := float(ConfigManager.get_value("scenery", "tree_skip_chance", 0.25))
	var lat_min := float(ConfigManager.get_value("scenery", "lateral_offset_min", 1.5))
	var lat_max := float(ConfigManager.get_value("scenery", "lateral_offset_max", 30.0))
	var scale_min := float(ConfigManager.get_value("scenery", "scale_min", 0.7))
	var scale_max := float(ConfigManager.get_value("scenery", "scale_max", 1.5))
	var default_weighted := _weighted_types(ConfigManager.get_value("scenery", "type_weights",
		{"pine": 3, "broadleaf": 3, "poplar": 2, "bush": 2, "rock": 1}))

	# 按里程段分桶：每段的树种、密度、树冠色板都不同，过渡带自动混合权重
	var placements := {}
	var i := 0
	while i < n:
		var info: Dictionary = {}
		if _route_ready():
			info = _route.sample(_distance_at_index(i, n))
		var weighted: Array[String] = default_weighted
		var skip := base_skip
		if not info.is_empty():
			var w: Dictionary = info["tree_weights"]
			if not w.is_empty():
				weighted = _weighted_types(w)
			skip = clampf(base_skip + (1.0 - float(info["tree_density"])) * 0.55, 0.0, 0.95)
		var seg_index := int(info.get("index", 0))
		var palette: Variant = info.get("tree_palette", null)
		var f := _frame_at(i)
		for side: float in [-1.0, 1.0]:
			if rng.randf() < skip:
				continue
			var offset := half + rng.randf_range(lat_min, lat_max)
			var base: Vector3 = f["point"] + f["normal"] * (side * offset)
			if _terrain.is_water(base.x, base.z):
				continue
			var s := rng.randf_range(scale_min, scale_max)
			var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3(s, s, s))
			var xform := Transform3D(basis, Vector3(base.x, _terrain.sample_height(base), base.z))
			var type: String = weighted[rng.randi() % weighted.size()]
			var key := "%s_%d" % [type, seg_index]
			if not placements.has(key):
				placements[key] = {"type": type, "palette": palette, "xforms": []}
			placements[key]["xforms"].append(xform)
		i += step + rng.randi_range(0, 2)

	# 每（树种 × 段）拼装占位几何体，树冠色板由风景段覆盖
	for key in placements:
		var entry: Dictionary = placements[key]
		var type: String = entry["type"]
		var spec: Dictionary = TREE_SPECS[type]
		var xforms: Array = entry["xforms"]
		if xforms.is_empty():
			continue
		if spec["trunk"] != null:
			var t: Array = spec["trunk"]
			var trunk_mesh := CylinderMesh.new()
			trunk_mesh.top_radius = t[0]
			trunk_mesh.bottom_radius = t[1]
			trunk_mesh.height = t[2]
			var trunk_mat := StandardMaterial3D.new()
			trunk_mat.albedo_color = TRUNK_COLOR
			_add_multimesh("Trees_%s_Trunk" % key, trunk_mesh, trunk_mat,
				_offset_xforms(xforms, float(t[2]) * 0.5))
		var crown: Dictionary = spec["crown"]
		var crown_colors: Array = crown["colors"]
		var pal: Variant = entry["palette"]
		if pal is Array and not (pal as Array).is_empty():
			crown_colors = pal
		var crown_buckets := {}
		for k in range(xforms.size()):
			var ci := k % crown_colors.size()
			if not crown_buckets.has(ci):
				crown_buckets[ci] = []
			crown_buckets[ci].append(xforms[k])
		for ci in crown_buckets:
			var c: Array = crown_colors[ci]
			var crown_mat := StandardMaterial3D.new()
			crown_mat.albedo_color = Color(c[0], c[1], c[2])
			_add_multimesh("Trees_%s_Crown%d" % [str(key), ci], _make_crown_mesh(crown),
				crown_mat, _offset_xforms(crown_buckets[ci], float(crown["y"])))

func _build_scatter() -> void:
	# 路侧草丛与野花散布，打破草地空旷感
	var n := _baked_points.size()
	if n < 3 or _terrain == null:
		return

	var half := _road_width * 0.5
	var avg_step := _total_length() / float(n)
	var rng := _make_rng(1)
	var step := maxi(1, int(round(float(ConfigManager.get_value("scenery", "tuft_spacing", 6.0)) / avg_step)))
	var lat_max := float(ConfigManager.get_value("scenery", "tuft_lateral_max", 18.0))
	var skip_chance := float(ConfigManager.get_value("scenery", "scatter_skip_chance", 0.35))
	var default_flower := float(ConfigManager.get_value("scenery", "flower_chance", 0.12))

	var tuft_buckets := {}
	var flower_buckets := {}
	var i := 0
	while i < n:
		var info: Dictionary = {}
		if _route_ready():
			info = _route.sample(_distance_at_index(i, n))
		var flower_chance := default_flower
		var tint: Array = [1.0, 1.0, 1.0]
		if not info.is_empty():
			flower_chance = float(info["flower_chance"])
			tint = info["tuft_tint"]
		var seg_index := int(info.get("index", 0))
		var f := _frame_at(i)
		for side: float in [-1.0, 1.0]:
			if rng.randf() < skip_chance:
				continue
			var offset := half + rng.randf_range(1.0, lat_max)
			var base: Vector3 = f["point"] + f["normal"] * (side * offset)
			if _terrain.is_water(base.x, base.z):
				continue
			var s := rng.randf_range(0.6, 1.6)
			var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3(s, s, s))
			var xform := Transform3D(basis, Vector3(base.x, _terrain.sample_height(base), base.z))
			var vi := rng.randi() % TUFT_COLORS.size()
			var key := "%d_%d" % [seg_index, vi]
			if not tuft_buckets.has(key):
				tuft_buckets[key] = {"vi": vi, "tint": tint, "xforms": []}
			tuft_buckets[key]["xforms"].append(xform)
			if rng.randf() < flower_chance:
				var fi := rng.randi() % FLOWER_COLORS.size()
				if not flower_buckets.has(fi):
					flower_buckets[fi] = []
				flower_buckets[fi].append(xform)
		i += step + rng.randi_range(0, 2)

	var tuft_mesh := CylinderMesh.new()
	tuft_mesh.top_radius = 0.02
	tuft_mesh.bottom_radius = 0.16
	tuft_mesh.height = 0.55
	for key in tuft_buckets:
		var entry: Dictionary = tuft_buckets[key]
		var c: Array = TUFT_COLORS[int(entry["vi"])]
		var t: Array = entry["tint"]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(minf(c[0] * t[0], 1.0), minf(c[1] * t[1], 1.0), minf(c[2] * t[2], 1.0))
		_add_multimesh("GrassTufts_%s" % str(key), tuft_mesh, mat,
			_offset_xforms(entry["xforms"], 0.25))

	var flower_mesh := SphereMesh.new()
	flower_mesh.radius = 0.10
	flower_mesh.height = 0.20
	for fi in flower_buckets:
		var c: Array = FLOWER_COLORS[fi]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(c[0], c[1], c[2])
		_add_multimesh("Flowers_%d" % fi, flower_mesh, mat,
			_offset_xforms(flower_buckets[fi], 0.35))

# ---------------------------------------------------------------- 沿路地标（按风景段布置的可欣赏景物）

var _landmark_parts: Dictionary = {}  # key -> {mesh, mat, xforms}
var _mesh_cache: Dictionary = {}

func _build_landmarks() -> void:
	if not _route_ready() or _terrain == null:
		return
	var n := _baked_points.size()
	if n < 3:
		return
	var total := _total_length()
	var half := _road_width * 0.5
	var lat_min := float(ConfigManager.get_value("scenic_route", "landmark_lateral_min", 26.0))
	var lat_max := float(ConfigManager.get_value("scenic_route", "landmark_lateral_max", 120.0))
	var density := maxf(float(ConfigManager.get_value("scenic_route", "landmark_density", 1.0)), 0.1)
	var rng := _make_rng(2)
	var placed := 0

	for seg in _route.get_segments():
		var kind := str(seg["landmark"])
		if kind.is_empty():
			continue
		var spacing := float(seg["landmark_spacing"]) / density
		var count := maxi(1, int(floor(float(seg["length"]) / spacing)))
		for k in range(count):
			var s := float(seg["start"]) + (float(k) + 0.5) * float(seg["length"]) / float(count)
			var idx := int(fposmod(s, total) / total * float(n)) % n
			var f := _frame_at(idx)
			for side: float in [-1.0, 1.0]:
				var offset := half + rng.randf_range(lat_min, lat_max)
				var base: Vector3 = f["point"] + f["normal"] * (side * offset)
				# 天然河道/桥位不放地标；湖畔段自带水面，允许靠近水体
				if kind != "lake" and _terrain.is_water(base.x, base.z):
					continue
				base.y = _terrain.sample_height(base)
				_place_landmark(kind, base, f["tangent"], rng)
				placed += 1

	_flush_landmark_parts()
	DebugLogger.log_msg("沿路地标生成完成：%d 处" % placed)

func _place_landmark(kind: String, center: Vector3, tangent: Vector3, rng: RandomNumberGenerator) -> void:
	var yaw := atan2(tangent.x, -tangent.z)
	match kind:
		"flower_field": _lm_flower_field(center, yaw, rng)
		"village": _lm_village(center, yaw, rng)
		"lake": _lm_lake(center, yaw)
		"snow_peak": _lm_snow_peak(center, yaw, rng)
		"autumn_grove": _lm_grove(center, yaw, rng,
			[Color(0.86, 0.44, 0.12), Color(0.90, 0.66, 0.16), Color(0.70, 0.26, 0.12)])
		"windmill": _lm_windmill(center, yaw)
		"rock_garden": _lm_rock_garden(center, yaw, rng)
		"pagoda": _lm_pagoda(center, yaw)

func _lm_xf(center: Vector3, yaw: float, local: Vector3) -> Transform3D:
	var b := Basis(Vector3.UP, yaw)
	return Transform3D(b, center + b * local)

func _lm_mesh(key: String, kind: String, a: float, b: float, c: float, radial: int) -> Mesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m: Mesh
	match kind:
		"box":
			var mb := BoxMesh.new()
			mb.size = Vector3(a, b, c)
			m = mb
		"cyl":
			var mc := CylinderMesh.new()
			mc.top_radius = a
			mc.bottom_radius = b
			mc.height = c
			mc.radial_segments = radial
			m = mc
		"sphere":
			var ms := SphereMesh.new()
			ms.radius = a
			ms.height = b
			m = ms
		_:
			m = BoxMesh.new()
	_mesh_cache[key] = m
	return m

func _lm_push(key: String, mesh: Mesh, color: Color, xf: Transform3D) -> void:
	if not _landmark_parts.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_landmark_parts[key] = {"mesh": mesh, "mat": mat, "xforms": []}
	_landmark_parts[key]["xforms"].append(xf)

func _lm_box(key: String, size: Vector3, color: Color, xf: Transform3D) -> void:
	_lm_push(key, _lm_mesh(key, "box", size.x, size.y, size.z, 0), color, xf)

func _lm_cyl(key: String, top: float, bottom: float, h: float, radial: int,
		color: Color, xf: Transform3D) -> void:
	_lm_push(key, _lm_mesh(key, "cyl", top, bottom, h, radial), color, xf)

func _lm_sphere(key: String, radius: float, height: float, color: Color, xf: Transform3D) -> void:
	_lm_push(key, _lm_mesh(key, "sphere", radius, height, 0.0, 0), color, xf)

func _lm_flower_field(center: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var colors := [Color(0.95, 0.85, 0.20), Color(0.92, 0.35, 0.35),
		Color(0.88, 0.88, 0.94), Color(0.66, 0.42, 0.78)]
	# 大面积色块做花田底色：远处就能看见成片彩色花海，而不是零星像素点
	var patch_i := rng.randi() % colors.size()
	_lm_box("lm_patch_%d" % patch_i, Vector3(32.0, 0.10, 24.0), colors[patch_i],
		_lm_xf(center, yaw, Vector3(0.0, 0.08, 0.0)))
	for gx in range(-4, 5):
		for gz in range(-3, 4):
			var local := Vector3(gx * 3.4 + rng.randf_range(-0.6, 0.6), 0.36,
				gz * 3.2 + rng.randf_range(-0.6, 0.6))
			var ci := rng.randi() % colors.size()
			_lm_sphere("lm_flower_%d" % ci, 0.30, 0.50, colors[ci],
				_lm_xf(center, yaw, local))

func _lm_village(center: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	for h in range(3):
		var local := Vector3((h - 1) * 14.0 + rng.randf_range(-2.0, 2.0), 0.0,
			rng.randf_range(-8.0, 8.0))
		_lm_box("lm_house_wall", Vector3(6.0, 4.0, 5.0), Color(0.92, 0.89, 0.80),
			_lm_xf(center, yaw, local + Vector3(0.0, 2.0, 0.0)))
		var roof_xf := _lm_xf(center, yaw, local + Vector3(0.0, 5.2, 0.0))
		roof_xf = roof_xf * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO)
		_lm_cyl("lm_house_roof", 0.0, 4.6, 2.6, 4, Color(0.60, 0.22, 0.18), roof_xf)
		_lm_box("lm_house_door", Vector3(1.2, 2.2, 0.12), Color(0.35, 0.24, 0.16),
			_lm_xf(center, yaw, local + Vector3(0.0, 1.1, -2.56)))
	for f in range(-2, 3):
		_lm_box("lm_fence", Vector3(2.4, 0.9, 0.15), Color(0.62, 0.50, 0.34),
			_lm_xf(center, yaw, Vector3(f * 5.0, 0.45, 14.0)))

func _lm_lake(center: Vector3, yaw: float) -> void:
	_lm_cyl("lm_lake_water", 30.0, 30.0, 0.4, 28, Color(0.20, 0.46, 0.62),
		_lm_xf(center, yaw, Vector3(0.0, 0.28, 0.0)))
	for k in range(24):
		var a := TAU * float(k) / 24.0
		_lm_cyl("lm_reed", 0.04, 0.08, 1.8, 4, Color(0.55, 0.60, 0.28),
			_lm_xf(center, yaw, Vector3(cos(a) * 33.0, 0.9, sin(a) * 33.0)))

func _lm_snow_peak(center: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	for k in range(3):
		var local := Vector3((k - 1) * 70.0, 0.0, -60.0 - rng.randf_range(0.0, 60.0))
		var h := rng.randf_range(45.0, 80.0)
		var r := h * 0.8
		_lm_cyl("lm_snow", 0.0, r, h, 8, Color(0.88, 0.92, 0.96),
			_lm_xf(center, yaw, local + Vector3(0.0, h * 0.5, 0.0)))
		_lm_cyl("lm_snowcap", 0.0, r * 0.35, h * 0.28, 8, Color(0.98, 0.99, 1.0),
			_lm_xf(center, yaw, local + Vector3(0.0, h * 0.86, 0.0)))

func _lm_grove(center: Vector3, yaw: float, rng: RandomNumberGenerator, colors: Array) -> void:
	for k in range(9):
		var local := Vector3(rng.randf_range(-18.0, 18.0), 0.0, rng.randf_range(-18.0, 18.0))
		_lm_cyl("lm_grove_trunk", 0.18, 0.26, 2.4, 6, Color(0.36, 0.26, 0.18),
			_lm_xf(center, yaw, local + Vector3(0.0, 1.2, 0.0)))
		var ci := k % colors.size()
		_lm_sphere("lm_grove_%d" % ci, 2.4, 3.6, colors[ci],
			_lm_xf(center, yaw, local + Vector3(0.0, 3.6, 0.0)))

func _lm_windmill(center: Vector3, yaw: float) -> void:
	_lm_cyl("lm_tower", 1.2, 2.4, 16.0, 10, Color(0.88, 0.88, 0.84),
		_lm_xf(center, yaw, Vector3(0.0, 8.0, 0.0)))
	_lm_box("lm_nacelle", Vector3(1.6, 1.6, 3.0), Color(0.80, 0.80, 0.78),
		_lm_xf(center, yaw, Vector3(0.0, 16.4, 0.6)))
	for k in range(3):
		var blade := _lm_xf(center, yaw, Vector3(0.0, 16.4, -1.6))
		blade = blade * Transform3D(Basis(Vector3.FORWARD, TAU * float(k) / 3.0),
			Vector3(0.0, 3.6, 0.0))
		_lm_box("lm_blade", Vector3(0.35, 7.2, 0.18), Color(0.94, 0.94, 0.92), blade)

func _lm_rock_garden(center: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	for k in range(6):
		var local := Vector3(rng.randf_range(-16.0, 16.0), 0.0, rng.randf_range(-16.0, 16.0))
		var s := rng.randf_range(2.0, 4.5)
		var xf := _lm_xf(center, yaw, local + Vector3(0.0, s * 0.4, 0.0))
		xf = xf * Transform3D(Basis.IDENTITY.scaled(Vector3(s, s * 0.8, s)), Vector3.ZERO)
		_lm_sphere("lm_rock", 1.0, 2.0, Color(0.48, 0.45, 0.42), xf)

func _lm_pagoda(center: Vector3, yaw: float) -> void:
	_lm_box("lm_pagoda_base", Vector3(12.0, 0.6, 12.0), Color(0.72, 0.68, 0.60),
		_lm_xf(center, yaw, Vector3(0.0, 0.3, 0.0)))
	for x in [-4.0, 4.0]:
		for z in [-4.0, 4.0]:
			_lm_cyl("lm_pagoda_pillar", 0.35, 0.35, 6.0, 8, Color(0.66, 0.18, 0.15),
				_lm_xf(center, yaw, Vector3(x, 3.6, z)))
	for tier in range(2):
		var roof_xf := _lm_xf(center, yaw, Vector3(0.0, 7.6 + tier * 2.6, 0.0))
		roof_xf = roof_xf * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO)
		_lm_cyl("lm_pagoda_roof%d" % tier, 0.0, 8.5 - tier * 3.0, 3.0, 4,
			Color(0.20, 0.42, 0.26), roof_xf)
	_lm_sphere("lm_pagoda_finial", 0.7, 1.4, Color(0.85, 0.68, 0.24),
		_lm_xf(center, yaw, Vector3(0.0, 11.8, 0.0)))

func _flush_landmark_parts() -> void:
	for key in _landmark_parts:
		var part: Dictionary = _landmark_parts[key]
		var xforms: Array[Transform3D] = []
		for xf in part["xforms"]:
			xforms.append(xf)
		_add_multimesh("Landmark_%s" % str(key), part["mesh"], part["mat"], xforms)

# ---------------------------------------------------------------- 植被辅助

## 确定性随机流：seed >= 0 时结果可复现，< 0 时每次运行随机
func _make_rng(stream: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var seed_val := int(ConfigManager.get_value("scenery", "seed", -1))
	if seed_val < 0:
		rng.randomize()
	else:
		rng.seed = seed_val + stream * 7919
	return rng

func _weighted_types(weights: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if weights.is_empty():
		out.append("broadleaf")
		return out
	for type in weights:
		if not TREE_SPECS.has(type):
			continue
		for w in range(maxi(1, int(weights[type]))):
			out.append(type)
	return out

func _make_crown_mesh(crown: Dictionary) -> Mesh:
	match crown["shape"]:
		"cone":
			var m := CylinderMesh.new()
			m.top_radius = 0.0
			m.bottom_radius = crown["bottom_radius"]
			m.height = crown["height"]
			return m
		"sphere":
			var m := SphereMesh.new()
			m.radius = crown["radius"]
			m.height = crown["height"]
			return m
		"column":
			var m := CylinderMesh.new()
			m.top_radius = crown["top_radius"]
			m.bottom_radius = crown["bottom_radius"]
			m.height = crown["height"]
			return m
	return BoxMesh.new()

## 在实例变换基础上叠加部件的局部高度偏移（随实例缩放同步缩放）
func _offset_xforms(xforms: Array, y_offset: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for xf in xforms:
		out.append(xf * Transform3D(Basis(), Vector3(0.0, y_offset, 0.0)))
	return out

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
	for side: float in [-1.0, 1.0]:
		var pole := MeshInstance3D.new()
		pole.name = "SignPole"
		pole.mesh = pole_mesh
		pole.material_override = pole_mat
		pole.position = Vector3(side * panel_w * 0.36, -(panel_y + panel_h * 0.5) * 0.5, 0.0)
		root.add_child(pole)

func _build_ground() -> void:
	# 用程序化起伏地形替代整块平面草地；走廊内自动压平，行车逻辑不受影响
	var terrain := TerrainSystemScript.new()
	terrain.name = "TerrainSystem"
	add_child(terrain)
	terrain.terrain_progress.connect(_on_terrain_progress)
	var chunk_rows: int = int(ConfigManager.get_value("terrain", "build_chunk_rows", 16))
	await terrain.generate(self, _route, chunk_rows)
	_terrain = terrain
