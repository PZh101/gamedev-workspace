class_name RoadSurface
extends RoadPart
## 路面本体：路面网格 + 边缘/中央标线 + 道路纵断面高程。
##
## ## 为什么标线要和路面共用同一批采样点
## 旧实现用离散 BoxMesh 逐段拼接标线，弯道/坡道处必然留缝，远处还会被抗锯齿碎成点；
## 连续网格带跟随曲线与纵断面，天然闭合无缝，且整个标线只有一次 draw call。
## 两者共用采样点还保证了"标线永远贴着路面边缘"，不会因为各自取点而错位。
##
## ## 纵断面为什么放在这里
## 纵断面（沿里程起伏的高程曲线）是路面的形状来源：路面网格与标线都按它取高程。
## 放在同一个组件里，改纵断面参数时只需要看一个文件。

## 路面 + 标线一次建完。
## 两者必须成对生成：共用同一批采样点才能保证"标线永远贴着路面边缘"。
func build(ctx: RoadContext) -> void:
	build_surface(ctx)
	build_markings(ctx)

## 路面网格：沿中心线左右各铺半个路宽的连续三角带 + 两侧路肩裙边
func build_surface(ctx: RoadContext) -> void:
	var n := ctx.points().size()
	if n < 3:
		return

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := ctx.road_width() * 0.5
	var skirt_drop: float = float(ConfigManager.get_value("road", "shoulder_skirt_depth", 1.5))

	for i in range(n):
		var f := ctx.frame_at(i)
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

	var road := MeshInstance3D.new()
	road.name = "RoadMesh"
	road.mesh = _build_mesh(vertices, uvs, indices, _road_material())
	add_child(road)

	# 路肩裙边：两侧路缘垂直向下的窄带，把路面边缘"压进"地形里，
	# 遮住地形粗网格（20m 格）与路面细采样（3m）之间线性插值的缝隙。
	if skirt_drop > 0.01:
		var skirt := MeshInstance3D.new()
		skirt.name = "RoadShoulderSkirt"
		skirt.mesh = _build_skirt(ctx, half, skirt_drop)
		add_child(skirt)

## 组装 ArrayMesh 的小工具（路面与裙边共用）
func _build_mesh(vertices: PackedVector3Array, uvs: PackedVector2Array,
		indices: PackedInt32Array, mat: Material) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	return mesh

func _road_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = RoadConstants.ROAD_ASPHALT
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

## 裙边网格：左右路缘各一条"路面边缘 → 下沉 skirt_drop"的双层窄带（双面）
func _build_skirt(ctx: RoadContext, half: float, drop: float) -> ArrayMesh:
	var n := ctx.points().size()
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var vcount := 0
	for side: float in [-1.0, 1.0]:
		var base := vcount
		for i in range(n):
			var f := ctx.frame_at(i)
			var p: Vector3 = f["point"]
			var normal: Vector3 = f["normal"]
			var edge := p + normal * (side * half)
			vertices.append(edge)
			vertices.append(edge + Vector3(0.0, -drop, 0.0))
			vcount += 2
		for i in range(n):
			var ni := (i + 1) % n
			var a := base + i * 2
			var b := a + 1
			var c := base + ni * 2
			var d := c + 1
			indices.append(a); indices.append(c); indices.append(b)
			indices.append(b); indices.append(c); indices.append(d)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	# 裙边颜色取路侧泥土色：贴着路缘看是一圈窄土边，与地形色自然衔接
	mat.albedo_color = Color(0.44, 0.40, 0.33)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh

## 道路标线：全部与路面共用同一批采样点生成连续三角带。
## 旧实现用离散 BoxMesh 逐段拼接，弯道/坡道处必然留缝，远处还会被抗锯齿碎成点；
## 连续网格带跟随曲线与纵断面，天然闭合无缝，且每类线一次 draw call。
##
## ## 车道布局（road.lanes 决定）
##   两侧白实线        路缘线（永远存在）
##   中央双黄线        分隔对向车流（两条平行线，间距 center_line_gap；
##                     实线/虚线由 road.center_line_dashed 决定）
##   车道分界白虚线    四车道时在 ±路宽/4，把同向两条车道分开
func build_markings(ctx: RoadContext) -> void:
	var n := ctx.points().size()
	if n < 3:
		return

	var half := ctx.road_width() * 0.5
	var avg_step := ctx.total_length() / float(n)
	var dash_step := maxi(1, int(round(float(ConfigManager.get_value("road", "marker_spacing", 9.0)) / avg_step)))
	var line_width := float(ConfigManager.get_value("road", "edge_line_width", 0.22))
	var line_offset := float(ConfigManager.get_value("road", "edge_line_offset", 0.05))
	var inset := float(ConfigManager.get_value("road", "edge_line_inset", 0.20))
	var dash_width := float(ConfigManager.get_value("road", "dash_line_width", 0.16))
	var lanes := maxi(2, int(ConfigManager.get_value("road", "lanes", 2)))

	# ---- 白色：路缘实线 + 同向车道分界虚线 ----
	var white_v := PackedVector3Array()
	var white_i := PackedInt32Array()
	for side: float in [-1.0, 1.0]:
		_append_solid_line(white_v, white_i, ctx, side * (half - inset), line_width, line_offset)
	if lanes >= 4:
		var divider := ctx.road_width() * 0.25
		for side: float in [-1.0, 1.0]:
			_append_dashed_line(white_v, white_i, ctx, side * divider, dash_width, line_offset, dash_step)
	_add_marking_mesh("RoadMarkings", white_v, white_i, Color(0.95, 0.95, 0.92))

	# ---- 黄色：中央双黄线（默认虚线，可配置切回实线） ----
	var c_width := float(ConfigManager.get_value("road", "center_line_width", 0.15))
	var c_gap := float(ConfigManager.get_value("road", "center_line_gap", 0.15))
	var c_off := (c_width + c_gap) * 0.5
	var c_dashed := bool(ConfigManager.get_value("road", "center_line_dashed", true))
	var yellow_v := PackedVector3Array()
	var yellow_i := PackedInt32Array()
	for side: float in [-1.0, 1.0]:
		if c_dashed:
			_append_dashed_line(yellow_v, yellow_i, ctx, side * c_off, c_width,
				line_offset, dash_step)
		else:
			_append_solid_line(yellow_v, yellow_i, ctx, side * c_off, c_width, line_offset)
	_add_marking_mesh("RoadCenterLines", yellow_v, yellow_i, Color(0.93, 0.78, 0.16))

## 沿某个横向偏移铺一条实线（闭环连续三角带）
func _append_solid_line(vertices: PackedVector3Array, indices: PackedInt32Array,
		ctx: RoadContext, offset: float, width: float, lift: float) -> void:
	var n := ctx.points().size()
	var base := vertices.size()
	for i in range(n):
		var f := ctx.frame_at(i)
		var normal: Vector3 = f["normal"]
		var p: Vector3 = f["point"] + normal * offset
		p.y += lift
		vertices.append(p - normal * (width * 0.5))
		vertices.append(p + normal * (width * 0.5))
	for i in range(n):
		var a := base + i * 2
		var b := a + 1
		var ni := (i + 1) % n
		var c := base + ni * 2
		var d := c + 1
		indices.append(a); indices.append(c); indices.append(b)
		indices.append(b); indices.append(c); indices.append(d)

## 沿某个横向偏移铺虚线：每段本身是连续四边形，段与段之间才是设计上的间隔
func _append_dashed_line(vertices: PackedVector3Array, indices: PackedInt32Array,
		ctx: RoadContext, offset: float, width: float, lift: float, step: int) -> void:
	var n := ctx.points().size()
	var i := 0
	while i < n:
		var f0 := ctx.frame_at(i)
		var f1 := ctx.frame_at((i + 1) % n)
		var base := vertices.size()
		for f: Dictionary in [f0, f1]:
			var normal: Vector3 = f["normal"]
			var p: Vector3 = f["point"] + normal * offset
			p.y += lift
			vertices.append(p - normal * (width * 0.5))
			vertices.append(p + normal * (width * 0.5))
		indices.append(base); indices.append(base + 2); indices.append(base + 1)
		indices.append(base + 1); indices.append(base + 2); indices.append(base + 3)
		i += step

## 标线网格：无光照材质，略高于路面避免 z-fighting
func _add_marking_mesh(node_name: String, vertices: PackedVector3Array,
		indices: PackedInt32Array, color: Color) -> void:
	if vertices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	mesh.surface_set_material(0, mat)
	var lines := MeshInstance3D.new()
	lines.name = node_name
	lines.mesh = mesh
	add_child(lines)

## 道路纵断面高程：整圈频率正弦波叠加（保证闭环连续），再做环形限坡夹逼
static func elevation_profile(count: int) -> PackedFloat32Array:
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
