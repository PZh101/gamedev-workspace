class_name RoadSigns
extends RoadPart
## 路牌：沿路肩每隔一段距离立一块地名牌（白框 + 绿底面板 + 中文地名 + 立柱）。
##
## ## 为什么路牌要正对来车
## 牌面朝向由"路面切线"决定：法线取切线的反方向，
## 因此车从远处驶来时正对着牌面，文字不会侧着或背着。
##
## ## 为什么文字用 Label3D 而不是贴图
## 地名来自 CSV，是运行时才知道的内容。贴图需要预渲染每一种地名，
## Label3D 则直接把文字转成网格，还能随距离调整清晰度。
##
## ## 文案随机流是独立的（stream 31）
## 地名组合顺序用单独一条随机流打散：即使地标/植被的随机流怎么调，
## 路牌的文字排列都不会跟着变。

## 沿路布置路牌
func build(ctx: RoadContext) -> void:
	var n := ctx.points().size()
	if n < 3:
		return

	var spacing: float = float(ConfigManager.get_value("road_sign", "spacing", 180.0))
	var count := maxi(1, int(round(ctx.total_length() / spacing)))
	var labels := _compose_sign_labels(count)
	if labels.is_empty():
		push_warning("RoadSystem: 路牌名称不足，已跳过路牌生成")
		return

	var half := ctx.road_width() * 0.5
	var offset := half + float(ConfigManager.get_value("road_sign", "lateral_offset", 2.5))
	var panel_w := float(ConfigManager.get_value("road_sign", "panel_width", 3.2))
	var panel_h := float(ConfigManager.get_value("road_sign", "panel_height", 1.6))
	var panel_y := float(ConfigManager.get_value("road_sign", "panel_center_height", 3.3))

	var sign_count := labels.size()
	for k in range(sign_count):
		var idx := int(float(k) * float(n) / float(sign_count)) % n
		var f := ctx.frame_at(idx)
		var p: Vector3 = f["point"]
		var tangent: Vector3 = f["tangent"]
		var normal: Vector3 = f["normal"]
		var z_axis := -tangent
		var x_axis := Vector3.UP.cross(z_axis).normalized()
		var basis := Basis(x_axis, Vector3.UP, z_axis)
		var center := p + normal * offset + Vector3(0.0, panel_y, 0.0)
		_create_sign(labels[k], basis, center, panel_w, panel_h, panel_y)

	DebugLogger.log_msg("路牌生成完成，共 %d 个" % sign_count)

## 把地名表与行政区后缀两两组合，再打散取前 N 个
func _compose_sign_labels(count: int) -> Array[String]:
	var labels: Array[String] = []
	var names := RoadLocationNames.load_names()
	if names.is_empty():
		return labels

	var suffixes: Array = ConfigManager.get_value(
		"road_sign", "suffixes", ["乡", "镇", "县", "区", "市", "省", "直辖市", "地区"]
	)
	var combos: Array[String] = []
	for base_name in names:
		for suffix in suffixes:
			combos.append(base_name + str(suffix))
	RoadRandom.shuffle_with_rng(combos, RoadRandom.make_rng(31))

	var take := mini(count, combos.size())
	for i in range(take):
		labels.append(combos[i])
	return labels

## 造一块路牌：牌框 + 面板 + 文字 + 两根立柱，全部挂在同一个根节点下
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
	label.font = AppFont.get_font()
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
