class_name RoadBridges
extends RoadPart
## 桥梁结构：路面与下方原始地形落差超阈值处，生成栏杆、侧梁与桥墩。
##
## ## 为什么桥位判定要看"原始地形"而不是"修正后地形"
## 地形系统会把道路走廊压平（否则路基会陷进坡里），所以修正后的高差永远是 0，
## 没法用来找桥。必须用未经走廊修正的 wild_height，才知道这里是"路架在山谷上"。
##
## ## 为什么桥墩要稀疏
## 桥墩每根都是一次几何提交，密集排列对性能是纯浪费；按固定间距放既足够
## 表达"这是桥"，又不会让桥面看起来像栅栏。

## 桥梁主体：栏杆 + 侧梁 + 稀疏桥墩
func build(ctx: RoadContext) -> void:
	var terrain = ctx.terrain
	if terrain == null:
		return
	var n := ctx.points().size()
	if n < 3:
		return

	var half := ctx.road_width() * 0.5
	var avg_step := ctx.total_length() / float(n)
	var threshold := float(ConfigManager.get_value("bridge", "height_threshold", 6.0))
	var pylon_every := maxi(1, int(round(float(ConfigManager.get_value("bridge", "pylon_spacing", 24.0)) / avg_step)))

	var rail_xforms: Array[Transform3D] = []
	var girder_xforms: Array[Transform3D] = []
	var pylon_xforms: Array[Transform3D] = []
	var bridge_len := 0.0
	var pylon_count := 0

	var i := 0
	while i < n:
		var p := ctx.points()[i]
		# 桥位以地形系统的统一标记为准（仅跨河谷处），避免普通上坡被误判成大桥
		if not terrain.is_bridge_at(p.x, p.z):
			i += 1
			continue
		var gap: float = maxf(p.y - float(terrain.sample_wild_height(p)), 1.0)
		if gap > threshold:
			bridge_len += avg_step
			var f := ctx.frame_at(i)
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

## 把"沿路点 + 朝向 + 高度"折成一个变换：道路方向决定偏航角，y 只做抬升
func _make_xform(p: Vector3, tangent: Vector3, y: float) -> Transform3D:
	var yaw := atan2(tangent.x, -tangent.z)
	return Transform3D(Basis(Vector3.UP, -yaw), p + Vector3(0.0, y, 0.0))
