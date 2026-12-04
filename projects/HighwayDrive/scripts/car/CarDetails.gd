class_name CarDetails
extends CarPart
## 车身细节：分模线 / 门把手 / 轮眉 / 侧裙 / 腰线折痕。
##
## 这一层不影响几何闭合，但决定了它看起来像"产品"还是像"散装模型"。

func _build_details() -> void:
	# 分模线：近黑的深缝。车门缝要是"漆面上一条黑线"就会像贴了条黑胶带，
	# 真车是"凹进去的一道槽 + 槽口一侧受光的棱"，两样都要有。
	var seam_mat := seam_material()
	# 门把手 / 腰线饰条：缎面金属，小面积高光件。
	var handle_mat := metal_trim_material()
	# 黑色护板：侧裙防擦条、轮眉内衬等橡胶件，哑光到几乎不反光。
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.045, 0.047, 0.052)
	trim_mat.roughness = 0.92
	trim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	for side in [-1.0, 1.0]:
			# --- 门缝：前门后缝、后门前缝、后门后缝 ---
			# 门缝要够宽才读得出"这是一扇门"。
			# 真车门缝在照片里约 4~5mm 宽、明显是深色线；
			# 这里用 14mm 宽的深色槽，配合上方的造型线一起用。
		for sz: float in [-0.44, 0.30, 0.86]:
				var sedge := CarDimensions.ext_edge_at(sz)
				var seam := MeshInstance3D.new()
				seam.name = "DoorSeam"
				var seam_mesh := BoxMesh.new()
				seam_mesh.size = Vector3(0.020, 0.66, 0.013)
				seam.mesh = seam_mesh
				seam.material_override = seam_mat
				seam.position = Vector3(side * (sedge.x - 0.006), sedge.y - 0.34, sz)
				seam.layers = 1
				add_child(seam)
				
				# 门缝一侧的亮边：分模线在真车上是"凹槽 + 一侧受光棱"，
				# 只画一条黑线会像贴了条黑胶带。
				var seam_lip := MeshInstance3D.new()
				seam_lip.name = "DoorSeamLip"
				var lip_mesh := BoxMesh.new()
				lip_mesh.size = Vector3(0.010, 0.66, 0.006)
				seam_lip.mesh = lip_mesh
				seam_lip.material_override = handle_mat
				seam_lip.position = Vector3(side * (sedge.x + 0.002), sedge.y - 0.34, sz + 0.009)
				seam_lip.layers = 1
				add_child(seam_lip)

			# --- 门把手：嵌在腰线下方 ---
			# 真车把手是嵌进门板的一个凹槽拉手，主体陷在蒙皮里，
			# 只露出一条指位开口。所以这里让把手主体**沉进车身**，
			# 只留一条窄的金属条露在外面，而不是一个外挂的方块。
			# 把手后面再补一块近黑的凹坑：没有这层阴影，
			# 金属条就是"贴在漆上的一根棍"，看不出是拉手。
		for hz: float in [-0.28, 0.46]:
				var hedge := CarDimensions.ext_edge_at(hz)
				var recess := MeshInstance3D.new()
				recess.name = "DoorHandleRecess"
				var recess_mesh := BoxMesh.new()
				recess_mesh.size = Vector3(0.010, 0.048, 0.160)
				recess.mesh = recess_mesh
				recess.material_override = seam_mat
				recess.position = Vector3(side * (hedge.x - 0.014), hedge.y - 0.100, hz)
				recess.layers = 1
				add_child(recess)

				var handle := MeshInstance3D.new()
				handle.name = "DoorHandle"
				var handle_mesh := BoxMesh.new()
				handle_mesh.size = Vector3(0.016, 0.030, 0.128)
				handle.mesh = handle_mesh
				handle.material_override = handle_mat
				# 主体压在蒙皮表面下，只留 8mm 露在外面
				handle.position = Vector3(side * (hedge.x - 0.004), hedge.y - 0.10, hz)
				handle.layers = 1
				add_child(handle)

				# 把手下方的高光条，让它在照片里读得出"这是个把手"
				var strip := MeshInstance3D.new()
				strip.name = "DoorHandleStrip"
				var strip_mesh := BoxMesh.new()
				strip_mesh.size = Vector3(0.010, 0.008, 0.120)
				strip.mesh = strip_mesh
				strip.material_override = handle_mat
				strip.position = Vector3(side * (hedge.x + 0.004), hedge.y - 0.086, hz)
				strip.layers = 1
				add_child(strip)

			# --- 腰线缎面饰条 ---
			# 一条沿腰线贯穿全车侧面的窄金属条。
			# 它把侧身分成上下两块，是"侧身不像一块平板"的第一功臣；
			# 真车这条线同时是窗框的下沿饰条。
		var belt_trim := MeshInstance3D.new()
		belt_trim.name = "BeltTrim"
		var belt_mesh := BoxMesh.new()
		belt_mesh.size = Vector3(0.012, 0.014, 2.34)
		belt_trim.mesh = belt_mesh
		belt_trim.material_override = handle_mat
		belt_trim.position = Vector3(side * (CarDimensions.HALF_W - 0.044), 0.006, 0.02)
		belt_trim.layers = 1
		add_child(belt_trim)

			# --- 车门造型线：贯穿前后门的腰线折痕 ---
			#
			# 真车侧面有一条从翼子板贯穿到后翼子板的折痕线（腰线）。
			# 它把侧身分成上下两块，是"侧身不像一块平板"的第一功臣。
		var crease := MeshInstance3D.new()
		crease.name = "BodyCrease"
		var crease_mesh := BoxMesh.new()
		crease_mesh.size = Vector3(0.014, 0.026, 2.70)
		crease.mesh = crease_mesh
		crease.material_override = trim_mat
		crease.position = Vector3(side * (CarDimensions.HALF_W - 0.014), -0.235, 0.02)
		crease.layers = 1
		add_child(crease)

		# --- 轮眉：轮拱外沿的钣金翻边 ---
		#
		# 这一件最容易露馅。做成独立黑环（悬在车身外侧的一圈粗方块），
		# 视觉上就是"贴上去的零件"。真车的轮眉是翼子板边缘向外翻起的一圈薄边，
		# 与车身同色、紧贴表面。所以这里用**车漆色**、且半径与车身侧面贴合，
		# 只在轮拱最外沿留一条 22mm 宽的窄边。
		for axle_z: float in [CarDimensions.FRONT_AXLE_Z, CarDimensions.REAR_AXLE_Z]:
			var arc_r := CarDimensions.WHEEL_R + 0.062
			var segs := 12
			for i in range(segs):
				# a = 0 是轮拱正上方；±1.55rad 覆盖轮拱前后的落地位置
				var a0 := lerpf(-1.55, 1.55, float(i) / float(segs - 1))
				var seg := MeshInstance3D.new()
				seg.name = "WheelArch"
				var seg_mesh := BoxMesh.new()
				seg_mesh.size = Vector3(0.016, 0.022, arc_r * 3.10 / float(segs) * 1.18)
				seg.mesh = seg_mesh
				# 车漆色：与翼子板浑然一体，不再是一圈黑环
				seg.material_override = paint_material()
				seg.position = Vector3(
				side * 0.858,
				CarDimensions.GROUND_Y + CarDimensions.WHEEL_R + cos(a0) * arc_r,
				axle_z + sin(a0) * arc_r
				)
				seg.rotation.x = a0
				seg.layers = 1
				add_child(seg)
				
				# 轮拱内壁：一圈深色挡泥板，把轮胎与车身之间的空隙遮住，
				# 否则从斜角能看穿车身内部。
			for i in range(segs + 1):
				var a0 := lerpf(-1.62, 1.62, float(i) / float(segs))
				var liner := MeshInstance3D.new()
				liner.name = "WheelLiner"
				var liner_mesh := BoxMesh.new()
				liner_mesh.size = Vector3(0.020, 0.050, arc_r * 3.10 / float(segs) * 1.30)
				liner.mesh = liner_mesh
				liner.material_override = trim_mat
				liner.position = Vector3(
				side * 0.822,
				CarDimensions.GROUND_Y + CarDimensions.WHEEL_R + cos(a0) * (arc_r - 0.030),
				axle_z + sin(a0) * (arc_r - 0.030)
				)
				liner.rotation.x = a0
				liner.layers = 1
				add_child(liner)

		# --- 侧裙：门下沿的一圈包围 ---
		#
		# 侧裙如果是一条悬空的黑方块，会像贴上去的板子；
		# 真实侧裙是车身下部外扩出来的一圈（同色），
		# 底沿再压一道深色防擦条。
		var skirt := MeshInstance3D.new()
		skirt.name = "SideSkirt"
		var skirt_mesh := BoxMesh.new()
		skirt_mesh.size = Vector3(0.022, 0.062, 1.86)
		skirt.mesh = skirt_mesh
		skirt.material_override = paint_material()
		skirt.position = Vector3(side * (CarDimensions.HALF_W - 0.012), -0.585, -0.10)
		skirt.layers = 1
		add_child(skirt)
		
		# 侧裙下沿的防擦条：紧贴地面的一条深色窄边
		var rocker := MeshInstance3D.new()
		rocker.name = "RockerTrim"
		var rocker_mesh := BoxMesh.new()
		rocker_mesh.size = Vector3(0.018, 0.030, 1.80)
		rocker.mesh = rocker_mesh
		rocker.material_override = trim_mat
		rocker.position = Vector3(side * (CarDimensions.HALF_W - 0.016), -0.632, -0.10)
		rocker.layers = 1
		add_child(rocker)

	# --- 引擎盖后缘缝 + 后备箱盖缝 ---
	for z: float in [CarDimensions.COWL_Z, CarDimensions.DECK_Z]:
		var edge := CarDimensions.ext_edge_at(z)
		var seam := MeshInstance3D.new()
		seam.name = "PanelSeam"
		var seam_mesh := BoxMesh.new()
		seam_mesh.size = Vector3(1.60, 0.014, 0.014)
		seam.mesh = seam_mesh
		seam.material_override = seam_mat
		seam.position = Vector3(0.0, edge.y + 0.004, z)
		seam.layers = 1
		add_child(seam)

	# --- 加油口盖 ---
	# 后翼子板上的一枚圆形盖板。它本身不显眼，
	# 但"这台车有加油口"这件事会让侧身立刻从抽象体变成一辆具体的车。
	var filler_edge := CarDimensions.ext_edge_at(1.28)
	var filler := MeshInstance3D.new()
	filler.name = "FuelFiller"
	var filler_mesh := CylinderMesh.new()
	filler_mesh.top_radius = 0.072
	filler_mesh.bottom_radius = 0.072
	filler_mesh.height = 0.010
	filler.mesh = filler_mesh
	filler.material_override = paint_material()
	filler.position = Vector3(0.840, filler_edge.y - 0.120, 1.28)
	filler.rotation.z = deg_to_rad(90.0)
	filler.layers = 1
	add_child(filler)

	var filler_ring := MeshInstance3D.new()
	filler_ring.name = "FuelFillerRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.070
	ring_mesh.outer_radius = 0.076
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 6
	filler_ring.mesh = ring_mesh
	filler_ring.material_override = seam_mat
	filler_ring.position = Vector3(0.845, filler_edge.y - 0.120, 1.28)
	filler_ring.rotation.z = deg_to_rad(90.0)
	filler_ring.layers = 1
	add_child(filler_ring)

# ---------------------------------------------------------------- 外形蒙皮
## 由断面表放样：相邻站位之间用四边形连接，得到连续的引擎盖 / 翼子板 / 车门 / 后备箱。

## 由 CarBody 调用：装配本部件
func build(scale: float = 1.0) -> void:
	_build_details()
