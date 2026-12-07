class_name RoadArrows
extends RoadPart
## 车道方向箭头：同向车道画前进方向，对向车道画反方向。
##
## ## 为什么需要
## 双向四车道 + 闭环，没有箭头时很难判断该走哪一侧。箭头只表达通行方向，
## 不参与任何驾驶判定；玩家逆行也不会被拦截（与现有护栏逻辑保持一致）。
##
## ## 摆放规则
## 每条车道中心各放一枚，每隔 road.arrow_spacing 米一组；
## 右侧两车道（玩家起步那一侧）指向沿路前进方向，左侧两车道反向。
## 箭头是单个平面网格 + MultiMesh 实例，整条闭环只有几百个实例。

func build(ctx: RoadContext) -> void:
	if ctx.points().size() < 3:
		return
	var spacing := float(ConfigManager.get_value("road", "arrow_spacing", 120.0))
	if spacing <= 0.0:
		return
	var n := ctx.points().size()
	var total := ctx.total_length()
	var step := maxi(1, int(round(spacing / maxf(total / float(n), 0.01))))
	var spec: Dictionary = RoadConstants.ARROW_SPEC
	var lane_width := ctx.road_width() \
		/ float(maxi(int(ConfigManager.get_value("road", "lanes", 4)), 2))
	var lanes_per_dir := maxi(int(ConfigManager.get_value("road", "lanes", 4)), 2) / 2
	var lift := float(spec["lift"])

	var xforms: Array[Transform3D] = []
	var i := 0
	while i < n:
		var fr := ctx.frame_at(i)
		var p: Vector3 = fr["point"]
		var tangent: Vector3 = fr["tangent"]
		var normal: Vector3 = fr["normal"]
		for lane in range(lanes_per_dir):
			var offset := lane_width * (float(lane) + 0.5)
			for side: float in [1.0, -1.0]:
				# 局部 +Z 对齐通行方向：右侧正向（沿切线），左侧反向
				var fwd := tangent * side
				var lat := -normal * side
				var up := fwd.cross(lat).normalized()
				var b := Basis(lat, up, fwd)
				var origin := p + normal * (side * offset) + up * lift
				xforms.append(Transform3D(b, origin))
		i += step

	if xforms.is_empty():
		return
	_add_multimesh("RoadArrows", _arrow_mesh(spec),
		_part_material(Color(0.92, 0.92, 0.86)), xforms)
	DebugLogger.log_msg("车道方向箭头：%d 枚" % xforms.size())

## 平面箭头网格：箭杆矩形 + 箭头三角，位于局部 XZ 平面、指向 +Z
func _arrow_mesh(spec: Dictionary) -> ArrayMesh:
	var shaft_hw := float(spec["shaft_half_width"])
	var shaft_len := float(spec["shaft_length"])
	var head_hw := float(spec["head_half_width"])
	var head_len := float(spec["head_length"])
	var verts := PackedVector3Array([
		Vector3(-shaft_hw, 0.0, 0.0),        # 0 箭杆左下
		Vector3(shaft_hw, 0.0, 0.0),         # 1 箭杆右下
		Vector3(shaft_hw, 0.0, shaft_len),   # 2 箭杆右上
		Vector3(-shaft_hw, 0.0, shaft_len),  # 3 箭杆左上
		Vector3(-head_hw, 0.0, shaft_len),   # 4 箭头左翼
		Vector3(head_hw, 0.0, shaft_len),    # 5 箭头右翼
		Vector3(0.0, 0.0, shaft_len + head_len),  # 6 箭尖
	])
	var normals := PackedVector3Array()
	for k in range(verts.size()):
		normals.append(Vector3.UP)
	# 逆时针（从上方看）绕序，保证法线朝上
	var indices := PackedInt32Array([0, 3, 2, 0, 2, 1, 4, 6, 5])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _part_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
