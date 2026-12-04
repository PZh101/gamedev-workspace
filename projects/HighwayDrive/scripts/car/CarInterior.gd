class_name CarInterior
extends CarPart
## 内饰总装：车顶内衬 / 立柱内饰 / 门板 / 地板 / 中控台 / 座椅。
##
## 全部由同一批锚点推导，柱脚落在前围与腰线上，
## 门槛落在车门蒙皮上沿，所以没有悬空缝隙与断口。


## 内饰网格：trim = 立柱 / 边梁 / 中控台，soft = 车顶内衬
var trim: MeshInstance3D
var soft: MeshInstance3D

func _build_cabin() -> void:
	# 内饰按材质分组：一个网格只能挂一种材质，
	# 想让"顶棚浅、门板中、护板深、地毯近黑"就必须拆成多组网格。
	var head := SurfaceBuilder.new()     # 车顶内衬（浅色织物）
	var b := SurfaceBuilder.new()        # 立柱 / 边梁 / 中控台（深色硬塑）
	var panel := SurfaceBuilder.new()    # 门板上饰板（包覆软料）
	var lower := SurfaceBuilder.new()    # 门下护板
	var seam := SurfaceBuilder.new()     # 门槛 / 腰线凹槽
	var carpet := SurfaceBuilder.new()   # 地毯 / 后搁板

	_build_headliner(head)
	_build_roof_rails(b)
	_build_a_pillars(b)
	_build_b_c_pillars(b)
	_build_belt_and_doors(b, panel, lower, seam)
	_build_floor(carpet)
	_build_console(b)
	_build_rear_shelf(carpet)

	trim = MeshInstance3D.new()
	trim.name = "CabinTrim"
	trim.mesh = b.to_mesh(CarDimensions.EYE_POS, true)
	trim.material_override = trim_material()
	trim.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(trim)

	soft = MeshInstance3D.new()
	soft.name = "CabinHeadliner"
	soft.mesh = head.to_mesh(CarDimensions.EYE_POS, true)
	soft.material_override = headliner_material()
	soft.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(soft)

	_mesh("CabinDoorPanel", panel.to_mesh(CarDimensions.EYE_POS, true), panel_material(), CarDimensions.COCKPIT_RENDER_LAYER)
	_mesh("CabinDoorLower", lower.to_mesh(CarDimensions.EYE_POS, true), trim_material(), CarDimensions.COCKPIT_RENDER_LAYER)
	_mesh("CabinSeams", seam.to_mesh(CarDimensions.EYE_POS, true), seam_material(), CarDimensions.COCKPIT_RENDER_LAYER)
	_mesh("CabinCarpet", carpet.to_mesh(CarDimensions.EYE_POS, true), carpet_material(), CarDimensions.COCKPIT_RENDER_LAYER)

## 车顶内衬：横向带一点拱度，前后缘与风挡上沿 / 后窗上沿对齐
##
## 宽度必须一直做到**车顶外皮边缘**（roof_half）：内衬差一截，
## 车顶外皮的下表面就会从内饰里露出来——从驾驶位看，
## 车顶边缘那条"红漆带"比仪表台的红更扎眼（它在画面左上角斜着切进来）。
## 内衬边缘与外皮边缘之间由车顶边梁（见下）盖住。

func _build_headliner(b: SurfaceBuilder) -> void:
	var zs := [CarDimensions.HEADER_Z, -0.20, 0.15, 0.50, CarDimensions.ROOF_REAR_Z]
	var rows: Array = []
	for z: float in zs:
		var half := CarDimensions.roof_half(z)
		var row: Array = []
		for f: float in [-1.0, -0.66, -0.40, 0.0, 0.40, 0.66, 1.0]:
			var x := half * f
			row.append(Vector3(x, CarDimensions.headliner_y(z) + CarDimensions.roof_crown(x), z))
		rows.append(row)
	SurfaceBuilder.grid(b, rows, 0)

## 车顶边梁（内饰）：从内衬边缘向外翻，压住车顶外皮边缘那条缝。
##
## 真车这一圈是深色的顶棚压条：它在车顶外皮边缘往下一折，
## 既挡住车顶漆面，又把顶棚与侧窗分开。少了它，
## 车顶外皮的下表面会从顶棚与侧窗的缝里露出来（从车内看就是一条红漆）。
## 外端比车漆的滴水沿还低一点，确保从任何角度看都盖得住。

func _build_roof_rails(b: SurfaceBuilder) -> void:
	var zs := [CarDimensions.HEADER_Z, -0.20, 0.15, 0.50, CarDimensions.ROOF_REAR_Z]
	for side in [-1.0, 1.0]:
		var rows: Array = []
		for z: float in zs:
			var half := CarDimensions.roof_half(z)
			rows.append([
				# 内端：与顶棚内衬齐平
				Vector3(side * (half - 0.002),
					CarDimensions.headliner_y(z) + CarDimensions.roof_crown(half), z),
				# 中段：沿车顶外皮边缘竖起来，把内衬与外皮之间那道缝封死
				Vector3(side * (half - 0.003),
					CarDimensions.roof_y(half, z) - 0.004, z),
				# 外端：向外翻下去，压住车漆的滴水沿（滴水沿有 32mm 高，
				# 内饰压条必须比它更长，否则车内还能看见一条红漆带）
				Vector3(side * (half + 0.024),
					CarDimensions.roof_y(half, z) - 0.068, z),
			])
		SurfaceBuilder.grid(b, rows, 0)

## A 柱内饰：从前围侧缘连到车顶前缘。
##
## 关键：这不是一片贴在漆面上的薄皮，而是一根**有体积的柱子**——
## 温室 A 柱漆面占 half..half+0.048，如果内饰只画一张共面的薄片，
## 斜视角下仍会从侧面漏出红漆，而且与漆面共面会产生 Z-fighting。
## 所以这里让内饰柱体的内表面比漆面**再靠内 0.022**，并做出 0.05 宽的柱面，
## 形成实体遮挡，从任何角度看都看不到漆。

func _build_a_pillars(b: SurfaceBuilder) -> void:
	for side in [-1.0, 1.0]:
		var inner: Array = []
		var mid: Array = []
		var outer: Array = []
		for z: float in [CarDimensions.COWL_Z, -0.78, CarDimensions.HEADER_Z]:
			var t := clampf((z - CarDimensions.COWL_Z) / (CarDimensions.HEADER_Z - CarDimensions.COWL_Z), 0.0, 1.0)
			var half := lerpf(0.745, 0.600, t)
			var y := lerpf(0.020, 0.450, t)
			# 内表面：明确位于漆面内侧（更靠近车内）
			inner.append(Vector3(side * (half - 0.022), y - 0.004, z))
			# 外表面：略微越过漆面外缘 0.004，确保无缝
			outer.append(Vector3(side * (half + 0.052), y + 0.002, z))
			mid.append(Vector3(side * (half + 0.014), y - 0.001, z))
		# 内侧朝驾驶舱的面（真正挡住红漆的那一片）
		var rows: Array = []
		for i in range(inner.size()):
			rows.append([inner[i], outer[i]])
		SurfaceBuilder.grid(b, rows, 0)
		# 柱体两个侧缘：从内表面折回，形成厚度
		for i in range(inner.size() - 1):
			b.add_quad(inner[i], mid[i], mid[i + 1], inner[i + 1], 0)
			b.add_quad(mid[i], outer[i], outer[i + 1], mid[i + 1], 0)

## B 柱与 C 柱内饰

func _build_b_c_pillars(b: SurfaceBuilder) -> void:
	for side in [-1.0, 1.0]:
		SurfaceBuilder.grid(b, [
			[Vector3(side * 0.640, -0.020, CarDimensions.B_PILLAR_Z - 0.030), Vector3(side * 0.640, -0.020, CarDimensions.B_PILLAR_Z + 0.030)],
			[Vector3(side * 0.590, 0.430, CarDimensions.B_PILLAR_Z - 0.030), Vector3(side * 0.590, 0.430, CarDimensions.B_PILLAR_Z + 0.030)],
		], 0)

		SurfaceBuilder.grid(b, [
			[Vector3(side * 0.585, 0.425, CarDimensions.ROOF_REAR_Z), Vector3(side * 0.640, 0.418, CarDimensions.ROOF_REAR_Z + 0.020)],
			[Vector3(side * 0.700, -0.004, 1.180), Vector3(side * 0.752, 0.004, 1.230)],
		], 0)

## 门槛 + 门板：腰线折线直接取自车身断面表上沿，因此门板上缘与蒙皮完全贴合。
## 门板做出上饰板 / 腰线 / 下饰板三层与一条腰线凹槽，
## 避免侧向看过去是一张平板。

func _build_belt_and_doors(trim: SurfaceBuilder, panel: SurfaceBuilder, lower: SurfaceBuilder, seam: SurfaceBuilder) -> void:
	for side in [-1.0, 1.0]:
		var belt_rows: Array = []
		var door_rows: Array = []
		var lower_rows: Array = []
		for z: float in CarDimensions.DOOR_STATIONS:
			var edge := CarDimensions.ext_edge_at(z)
			# 门槛（窗台）：从车身蒙皮外缘盖到门板内缘，承托侧窗下沿
			belt_rows.append([
				Vector3(side * (edge.x - 0.006), edge.y - 0.016, z),
				Vector3(side * (CarDimensions.DOOR_INNER_W + 0.020), edge.y - 0.038, z),
			])
			# 门板上饰板
			door_rows.append([
				Vector3(side * CarDimensions.DOOR_INNER_W, edge.y - 0.036, z),
				Vector3(side * (CarDimensions.DOOR_INNER_W - 0.012), edge.y - 0.175, z),
			])
			# 腰线凹槽：上饰板与下饰板之间内收的一道
			lower_rows.append([
				Vector3(side * (CarDimensions.DOOR_INNER_W - 0.012), edge.y - 0.175, z),
				Vector3(side * (CarDimensions.DOOR_INNER_W - 0.034), edge.y - 0.195, z),
			])
		# 门槛与腰线凹槽压成近黑的深缝：
		# 一条"浅—黑—深"的带子比任何贴纸都更能说明"这是一扇门"
		SurfaceBuilder.grid(seam, belt_rows, 0)
		SurfaceBuilder.grid(panel, door_rows, 0)
		SurfaceBuilder.grid(seam, lower_rows, 0)

		# 下饰板：从腰线一直落到地板，与门板下沿相接
		var lower_panel: Array = []
		for z: float in CarDimensions.DOOR_STATIONS:
			var edge := CarDimensions.ext_edge_at(z)
			lower_panel.append([
				Vector3(side * (CarDimensions.DOOR_INNER_W - 0.034), edge.y - 0.195, z),
				Vector3(side * (CarDimensions.DOOR_INNER_W - 0.028), CarDimensions.FLOOR_Y, z),
			])
		SurfaceBuilder.grid(lower, lower_panel, 0)
		# 扶手 / 储物袋 / 门把手 / 扬声器网罩由 CarDoorTrim 负责：
		# 它们是"门内饰板细节"这一职责，单独成件后门板才有层次。

## 地板：中间有传动轴隆起，边缘与门板下沿相接

func _build_floor(b: SurfaceBuilder) -> void:
	var zs := [-1.00, -0.55, 0.00, 0.55, 1.05]
	var xs := [-0.630, -0.450, -0.225, 0.0, 0.225, 0.450, 0.630]
	var rows: Array = []
	for z: float in zs:
		var row: Array = []
		for x: float in xs:
			var bump := 0.09 * clampf(1.0 - absf(x) / 0.40, 0.0, 1.0)
			row.append(Vector3(x, CarDimensions.FLOOR_Y + bump, z))
		rows.append(row)
	SurfaceBuilder.grid(b, rows, 0)

## 仪表台：从风挡根部一路向后下沉的连续台面，右端延伸到副驾侧。
##
## 形状按真车重排：
##   · 顶面在驾驶员正前方是**平的**（y ≈ -0.020），不是从前围一路塌下去的斜楔；
##   · 仪表组所在的矩形区域只做**浅凹**（18mm），配合仪表罩形成"嵌进去"的关系；
##     凹陷如果挖太深，仪表组就会像台面上的显示器一样浮空——这正是"突兀"的来源；
##   · 前缘下折高度收窄，避免整块台面像一堵厚墙。

func _build_console(b: SurfaceBuilder) -> void:
	var zs := [-0.66, -0.35, 0.00, 0.35]
	var top_rows: Array = []
	var side_l: Array = []
	var side_r: Array = []
	for z: float in zs:
		var t := (z - (-0.66)) / (0.35 - (-0.66))
		var y := lerpf(-0.290, -0.215, t)
		top_rows.append([Vector3(-0.110, y, z), Vector3(0.140, y, z)])
		side_l.append([Vector3(-0.110, y, z), Vector3(-0.110, y - 0.22, z)])
		side_r.append([Vector3(0.140, y - 0.22, z), Vector3(0.140, y, z)])
	SurfaceBuilder.grid(b, top_rows, 0)
	SurfaceBuilder.grid(b, side_l, 0)
	SurfaceBuilder.grid(b, side_r, 0)

	var stick := MeshInstance3D.new()
	stick.name = "GearLever"
	var stick_mesh := CylinderMesh.new()
	stick_mesh.top_radius = 0.014
	stick_mesh.bottom_radius = 0.020
	stick_mesh.height = 0.13
	stick.mesh = stick_mesh
	stick.material_override = knob_material()
	stick.position = Vector3(0.015, -0.330, -0.470)
	stick.rotation.x = deg_to_rad(-10.0)
	stick.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(stick)

## 座椅由 CarSeatTrim 负责（坐垫 / 靠背 / 头枕 / 侧翼 / 分缝），
## 单独成件后座椅才有"皮革拼块"的层次，也不用把门板和座椅塞进同一个函数。

## 后窗下的行李厢盖板

func _build_rear_shelf(b: SurfaceBuilder) -> void:
	SurfaceBuilder.grid(b, [
		[Vector3(-0.680, 0.040, 1.360), Vector3(0.680, 0.040, 1.360)],
		[Vector3(-0.670, 0.020, 1.560), Vector3(0.670, 0.020, 1.560)],
	], 0)

# ---------------------------------------------------------------- 玻璃
## 风挡 / 侧窗 / 后窗：贴在温室框内的半透明玻璃

## 由 CarBody 调用：装配本部件
func build(scale: float = 1.0) -> void:
	_build_cabin()
