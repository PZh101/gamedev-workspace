class_name CarDashboard
extends CarPart
## 仪表台总装：台面 / 软包 / 仪表罩座 / 通风与中控屏。
##
## 仪表组与台面是长在一起的一体件，不是浮在台面上的显示器。
##
## 材质与层次的设计意图（为什么这么做，而不是"换个颜色"）：
##   · 台面一律**深炭灰软包**（metallic = 0，roughness ≥ 0.92）。
##     真车仪表台从不用车身漆色——视线正前方糊一大片红漆，
##     座舱会立刻退回"散装模型"的状态，这是内饰像不像产品的分水岭；
##   · 层次靠**结构细节**拉开（分缝线 / 导流片 / 刻度环 / 饰条），
##     而不是靠颜色深浅堆叠。堆出来的层次在真实光照下一眼就露馅，
##     真车的层次来自"这块板和那块板之间有缝、有折、有铰链"；
##   · 车身色只**压一条细饰条**在前缘——出现，但不成面。
##
## 中控台（屏幕 / 外框 / 遮光罩 / 出风口 / 空调旋钮 / 屏幕文字）已拆到
## CarCenterStack.gd：它有自己的坐标系（按屏幕倾角整体旋转），
## 和台面那种"贴在驾驶舱曲面上"的件放在一起会让两个坐标系互相干扰。
## 本组件只负责"长在台面上"的东西：台面、软包、饰条、分缝线、
## 仪表罩座与压条、台面两侧的远端出风口。

# ---------------------------------------------------------------- 布局常量
## 台面横向缎面特征线的宽度 / 抬升量。
## 属于仪表台自身的装饰布局（CarDimensions 此刻正被他人并发编辑，暂放本文件）。
const TRIM_LINE_W := 0.022
const TRIM_LINE_LIFT := 0.0022

# ---------------------------------------------------------------- 曲面查询
## 台面半宽（与建网格时同一条曲线）
func _dash_half(z: float) -> float:
	return CarDimensions.dash_half_at(z)

## 台面实际高度：仪表组正下方只做 18mm 浅凹，让仪表罩"坐"进台面而不是浮在上面
func _dash_surface_y(x: float, z: float) -> float:
	return CarDimensions.dash_surface_y(x, z)

## 按站位生成台面的一排顶点（软包段与硬塑段共用同一条曲面）
func _dash_rows(zs: Array) -> Array:
	var rows: Array = []
	for z: float in zs:
		var half := _dash_half(z)
		var xs := [-half, -half * 0.75, -half * 0.48, -half * 0.22, 0.0,
			half * 0.22, half * 0.48, half * 0.75, half]
		var row: Array = []
		for x: float in xs:
			row.append(Vector3(x, _dash_surface_y(x, z), z))
		rows.append(row)
	return rows

## 在台面上铺一条贴面窄条（分缝线 / 饰条用）。
## 纵向长条必须沿 z 细分：台面是一条**曲面**，用一条大 quad 跨过去
## 会整条插进台面里，斜看就只剩两个端头。
func _dash_strip(b: SurfaceBuilder, x0: float, x1: float, z0: float, z1: float, lift: float) -> void:
	var steps := 8
	var rows: Array = []
	for i in range(steps + 1):
		var z := lerpf(z0, z1, float(i) / float(steps))
		var row: Array = []
		for x: float in [x0, x1]:
			row.append(Vector3(x, _dash_surface_y(x, z) + lift, z))
		rows.append(row)
	SurfaceBuilder.grid(b, rows, 0)

# ---------------------------------------------------------------- 台面
## 台面 + 饰条 + 分缝线。
##
## 台面拆成两段材质不是随手为之：
##   · 靠风挡的一段是**软包**（触感件，驾驶时手肘会搭）；
##   · 靠驾驶员的一段是**硬塑**（出风与控制件所在的结构区）。
## 两段之间压一条深色分缝线，座舱就有了"这一块和那一块不是一体的"的感觉。
func _build_dashboard() -> void:
	var pad := SurfaceBuilder.new()       # 上段软包
	var fascia := SurfaceBuilder.new()    # 下段硬塑 + 前挡下折
	var accent := SurfaceBuilder.new()    # 车身色饰条
	var seam := SurfaceBuilder.new()      # 分缝线

	SurfaceBuilder.grid(pad, _dash_rows(CarDimensions.DASH_PAD_STATIONS), 0)
	SurfaceBuilder.grid(fascia, _dash_rows(CarDimensions.DASH_FASCIA_STATIONS), 0)

	# 正面下折到脚踏区（下折高度收窄，台面不再像一堵厚墙）
	SurfaceBuilder.grid(fascia, [
		[
			Vector3(-CarDimensions.DASH_FOLD_HALF_FRONT, CarDimensions.DASH_Y_REAR, CarDimensions.DASH_REAR_Z),
			Vector3(CarDimensions.DASH_FOLD_HALF_FRONT, CarDimensions.DASH_Y_REAR, CarDimensions.DASH_REAR_Z),
		],
		[
			Vector3(-CarDimensions.DASH_FOLD_HALF_REAR, CarDimensions.DASH_FOLD_Y, CarDimensions.DASH_FOLD_Z),
			Vector3(CarDimensions.DASH_FOLD_HALF_REAR, CarDimensions.DASH_FOLD_Y, CarDimensions.DASH_FOLD_Z),
		],
	], 0)

	# 仪表台前缘的包边：一条窄的深色饰条，压住台面与挡风玻璃之间的接缝。
	# 真车这里是"风挡下沿的密封条 + 遮阳板根部"，缺了它台面就像被切断的薄片。
	var edge_h := CarDimensions.DASH_EDGE_HALF
	var edge_h2 := edge_h - CarDimensions.DASH_EDGE_TAPER
	SurfaceBuilder.grid(fascia, [
		[
			Vector3(-edge_h, CarDimensions.DASH_Y_FRONT, CarDimensions.DASH_FRONT_Z),
			Vector3(edge_h, CarDimensions.DASH_Y_FRONT, CarDimensions.DASH_FRONT_Z),
		],
		[
			Vector3(-edge_h2, CarDimensions.DASH_Y_FRONT + CarDimensions.DASH_EDGE_LIFT,
				CarDimensions.DASH_FRONT_Z + CarDimensions.DASH_EDGE_SETBACK),
			Vector3(edge_h2, CarDimensions.DASH_Y_FRONT + CarDimensions.DASH_EDGE_LIFT,
				CarDimensions.DASH_FRONT_Z + CarDimensions.DASH_EDGE_SETBACK),
		],
	], 0)

	# 缎面饰条：压在靠风挡的一条窄边上，把台面本体与风挡下沿分开。
	# **这里绝不能用车身漆色**——内饰里出现车身色就会被读成"台面是车壳翻过来的"，
	# 正是"散装感"的来源。同色系缎面（浅灰、微反光）才有饰条的分量。
	var trim_z0 := CarDimensions.DASH_FRONT_Z + CarDimensions.DASH_TRIM_INSET
	_dash_strip(accent, -CarDimensions.DASH_TRIM_HALF, CarDimensions.DASH_TRIM_HALF,
		trim_z0, trim_z0 + CarDimensions.DASH_TRIM_WIDTH, CarDimensions.DASH_TRIM_LIFT)

	# 横向缎面特征线：压在软包与硬塑的交界处（分缝线正下方）。
	# 这是台面上唯一能横向贯通的大特征线——只靠 8mm 的深色缝是读不出来的：
	# 掠射角下那条缝折算到屏幕上只有 4px；换成 22mm 的缎面亮线后有 11px，
	# 台面才会从"一整块平板"变成"被设计过的面板"。
	var line_z0 := CarDimensions.DASH_SEAM_Z + CarDimensions.DASH_SEAM_W
	_dash_strip(accent, -CarDimensions.DASH_SEAM_HALF, CarDimensions.DASH_SEAM_HALF,
		line_z0, line_z0 + TRIM_LINE_W, TRIM_LINE_LIFT)

	# 横向分缝线：软包段与硬塑段的交界
	_dash_strip(seam, -CarDimensions.DASH_SEAM_HALF, CarDimensions.DASH_SEAM_HALF,
		CarDimensions.DASH_SEAM_Z, CarDimensions.DASH_SEAM_Z + CarDimensions.DASH_SEAM_W,
		CarDimensions.DASH_SEAM_LIFT)
	# 纵向分缝线：把台面分成仪表 / 中控 / 副驾三个功能区
	for zx: float in CarDimensions.DASH_ZONE_X:
		_dash_strip(seam, zx, zx + CarDimensions.DASH_SEAM_W,
			CarDimensions.DASH_ZONE_Z0, CarDimensions.DASH_ZONE_Z1, CarDimensions.DASH_SEAM_LIFT)

	_mesh("DashPad", pad.to_mesh(CarDimensions.EYE_POS, true), pad_material(), CarDimensions.COCKPIT_RENDER_LAYER)
	_mesh("DashFascia", fascia.to_mesh(CarDimensions.EYE_POS, true), trim_material(), CarDimensions.COCKPIT_RENDER_LAYER)
	_mesh("DashAccent", accent.to_mesh(CarDimensions.EYE_POS, true), accent_trim_material(), CarDimensions.COCKPIT_RENDER_LAYER)
	_mesh("DashSeams", seam.to_mesh(CarDimensions.EYE_POS, true), seam_material(), CarDimensions.COCKPIT_RENDER_LAYER)

## 仪表组安装座：从台面长出来的一块楔形，把面板接回台面，避免"贴片"感。
##
## 座体是一个**向后（朝风挡方向）延伸并埋进台面的盒子**：
## 面板正面在 CarDimensions.CLUSTER_POS，盒体后端下沉到台面以下，所以从侧面看
## 仪表组与台面是一体长出来的，而不是一个浮在台面上的方盒子。
##
## 几何与位置一律照旧：这块罩座是仪表组"长在台面上"的唯一依据，
## 动它就会改变仪表组与方向盘之间那 9° 的可见关系。

func _build_cluster_pod(b: SurfaceBuilder) -> void:
	var tilt := deg_to_rad(CarDimensions.CLUSTER_TILT_DEG)
	var up := Vector3(0.0, cos(tilt), -sin(tilt))      # 面板"向上"方向（倾后）
	var hw := CarDimensions.CLUSTER_SIZE.x * 0.5 + CarDimensions.DASH_POD_MARGIN
	var hh := CarDimensions.CLUSTER_SIZE.y * 0.5 + CarDimensions.DASH_POD_MARGIN
	var c := CarDimensions.CLUSTER_POS
	var corners := [
		c + Vector3(-hw, 0.0, 0.0) - up * hh,
		c + Vector3(hw, 0.0, 0.0) - up * hh,
		c + Vector3(hw, 0.0, 0.0) + up * hh,
		c + Vector3(-hw, 0.0, 0.0) + up * hh,
	]
	# 罩口（面板开口处）
	b.add_quad(corners[0], corners[1], corners[2], corners[3], 0)
	# 罩壁向后延伸，末端下沉埋进台面
	var back: Array = []
	for p: Vector3 in corners:
		back.append(Vector3(p.x, p.y - CarDimensions.DASH_POD_BACK_DROP,
			p.z - CarDimensions.DASH_POD_BACK_SETBACK))
	for i in range(4):
		var j := (i + 1) % 4
		b.add_quad(corners[i], back[i], back[j], corners[j], 0)
	b.add_quad(back[0], back[1], back[2], back[3], 0)

## 仪表罩座外圈的装饰压条：沿罩口再外扩一圈的窄条。
## 真实仪表组的罩体和台面之间有一圈塑料压条，缺了它罩座就像贴上去的纸板。
func _build_cluster_bezel() -> void:
	var tilt := deg_to_rad(CarDimensions.CLUSTER_TILT_DEG)
	var up := Vector3(0.0, cos(tilt), -sin(tilt))
	var fwd := Vector3(0.0, sin(tilt), cos(tilt))
	var hw := CarDimensions.CLUSTER_SIZE.x * 0.5 + CarDimensions.DASH_POD_MARGIN
	var hh := CarDimensions.CLUSTER_SIZE.y * 0.5 + CarDimensions.DASH_POD_MARGIN
	var c := CarDimensions.CLUSTER_POS
	# 压条比罩口再外扩，向驾驶员方向抬 6mm
	var ow := hw + CarDimensions.DASH_BEZEL_MARGIN
	var oh := hh + CarDimensions.DASH_BEZEL_MARGIN
	var outer := [
		c + Vector3(-ow, 0.0, 0.0) - up * oh + fwd * 0.006,
		c + Vector3(ow, 0.0, 0.0) - up * oh + fwd * 0.006,
		c + Vector3(ow, 0.0, 0.0) + up * oh + fwd * 0.006,
		c + Vector3(-ow, 0.0, 0.0) + up * oh + fwd * 0.006,
	]
	var b := SurfaceBuilder.new()
	for i in range(4):
		var j := (i + 1) % 4
		b.add_quad(outer[i], outer[j], corners_of(c, hw, hh, up, i), corners_of(c, hw, hh, up, j), 0)
	_mesh("ClusterBezel", b.to_mesh(CarDimensions.EYE_POS, true), accent_trim_material(), CarDimensions.COCKPIT_RENDER_LAYER)

## 取罩口四个角（供压条引用）
func corners_of(c: Vector3, hw: float, hh: float, up: Vector3, i: int) -> Vector3:
	var sx := -1.0 if i == 0 or i == 3 else 1.0
	var sy := -1.0 if i == 0 or i == 1 else 1.0
	return c + Vector3(sx * hw, 0.0, 0.0) + up * (sy * hh)

## 这两个是"远端出风口"，位置在仪表台最外侧，朝驾驶员方向开，
## 因此它们与台面之间必须贴合——底面沉进台面 6mm，绝不能浮着一块。
func _build_side_vents() -> void:
	for side: float in [-1.0, 1.0]:
		var z := CarDimensions.DASH_SIDE_VENT_Z
		var x := side * CarDimensions.DASH_SIDE_VENT_X
		# 台面在该处的局部斜率：出风口要跟着台面一起倾，才不会一头翘在台面外
		var slope := CarDimensions.dash_slope_at(z)
		var root := Node3D.new()
		root.name = "SideVent" + ("R" if side > 0.0 else "L")
		root.position = Vector3(x, _dash_surface_y(x, z) - 0.006, z)
		root.rotation.x = deg_to_rad(rad_to_deg(atan(slope)))
		add_child(root)

		# 外框四根
		var hw := CarDimensions.DASH_SIDE_VENT_HALF_W
		var hd := CarDimensions.DASH_SIDE_VENT_HALF_D
		var specs := [
			[Vector3(-hw, 0.0, 0.0), Vector3(0.007, hd * 2.0, 0.012)],
			[Vector3(hw, 0.0, 0.0), Vector3(0.007, hd * 2.0, 0.012)],
			[Vector3(0.0, 0.0, -hd), Vector3(hw * 2.0, 0.007, 0.012)],
			[Vector3(0.0, 0.0, hd), Vector3(hw * 2.0, 0.007, 0.012)],
		]
		for i in range(specs.size()):
			var bar := MeshInstance3D.new()
			bar.name = "SideVentFrame%d" % i
			var bar_mesh := BoxMesh.new()
			bar_mesh.size = specs[i][1]
			bar.mesh = bar_mesh
			bar.material_override = vent_bezel_material()
			bar.position = specs[i][0] + Vector3(0.0, 0.004, 0.0)
			bar.layers = CarDimensions.COCKPIT_RENDER_LAYER
			root.add_child(bar)

		# 内陷槽
		var slot := MeshInstance3D.new()
		slot.name = "SideVentSlot"
		var slot_mesh := BoxMesh.new()
		slot_mesh.size = Vector3(hw * 2.0 - 0.010, 0.020, hd * 2.0 - 0.010)
		slot.mesh = slot_mesh
		slot.material_override = vent_slot_material()
		slot.position = Vector3(0.0, -0.006, 0.0)
		slot.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(slot)

		# 导流片
		for i in range(3):
			var louver := MeshInstance3D.new()
			louver.name = "SideVentLouver%d" % i
			var louver_mesh := BoxMesh.new()
			louver_mesh.size = Vector3(hw * 2.0 - 0.016, 0.005, 0.020)
			louver.mesh = louver_mesh
			louver.material_override = vent_louver_material()
			var u := (float(i) + 0.5) / 3.0
			louver.position = Vector3(0.0, -0.002, lerpf(-hd * 0.60, hd * 0.60, u))
			louver.rotation.x = deg_to_rad(12.0)
			louver.layers = CarDimensions.COCKPIT_RENDER_LAYER
			root.add_child(louver)

		# 中央调节环
		var ring := MeshInstance3D.new()
		ring.name = "SideVentAdjuster"
		var ring_mesh := CylinderMesh.new()
		ring_mesh.top_radius = 0.009
		ring_mesh.bottom_radius = 0.009
		ring_mesh.height = 0.009
		ring.mesh = ring_mesh
		ring.material_override = knob_material()
		ring.position = Vector3(0.0, 0.0, -0.002)
		ring.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(ring)

## 由 CarBody 调用：装配本部件。
## 台面、软包、仪表罩座、通风中控屏是**同一次装配**里长出来的，
## 分开做就会出现"面板浮在台面上"的突兀感。
func build(scale: float = 1.0) -> void:
	_build_dashboard()
	_build_cluster_pod_mesh()
	_build_cluster_bezel()
	_build_side_vents()

## 仪表罩座单独成网格（几何与历史版本完全一致，只换材质）
func _build_cluster_pod_mesh() -> void:
	var b := SurfaceBuilder.new()
	_build_cluster_pod(b)
	_mesh("ClusterPod", b.to_mesh(CarDimensions.EYE_POS, true), trim_material(), CarDimensions.COCKPIT_RENDER_LAYER)
