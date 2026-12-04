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

## 路面网格：沿中心线左右各铺半个路宽的连续三角带
func build_surface(ctx: RoadContext) -> void:
	var n := ctx.points().size()
	if n < 3:
		return

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := ctx.road_width() * 0.5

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

	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()

	# 两侧实线：闭环三角带，顶点直接取路面采样点（含高程），随弯道与坡度连续
	for side: float in [-1.0, 1.0]:
		var base := vertices.size()
		for i in range(n):
			var f := ctx.frame_at(i)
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
		var f0 := ctx.frame_at(i)
		var f1 := ctx.frame_at((i + 1) % n)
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
