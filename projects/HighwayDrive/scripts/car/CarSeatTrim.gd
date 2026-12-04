class_name CarSeatTrim
extends CarPart
## 座椅总成：坐垫 + 靠背 + 头枕 + 侧翼 + 分缝线。
##
## 真车座椅是**分块皮革缝出来的**，不是一个斜着的灰盒子：
##   中间是软的坐垫 → 两侧是翻起来的侧翼（人靠上去有支撑）→
##   靠背上有竖向分缝与横向分缝 → 顶上还有一颗独立的头枕。
## 这些层次全靠"凸出来的边"和"凹下去的缝"做出来，颜色只是最后一步。

# ---------------------------------------------------------------- 坐垫

## 坐垫：横向做成"中间低、两侧高"的冠状面。
## 侧翼不是另贴上去的零件，而是坐垫本体的一部分——所以这里用同一张网格
## 按列抬高，而不是叠两块板（叠板会露出接缝，像拼装玩具）。
func _build_cushion(b: SurfaceBuilder, side: float) -> void:
	var cx: float = side * CarDimensions.SEAT_X
	var rows: Array = []
	for i in range(5):
		var t := float(i) / 4.0
		var z := lerpf(CarDimensions.SEAT_CUSHION_Z0, CarDimensions.SEAT_CUSHION_Z1, t)
		var y := lerpf(CarDimensions.SEAT_CUSHION_Y0, CarDimensions.SEAT_CUSHION_Y1, t)
		var hw := lerpf(CarDimensions.SEAT_CUSHION_HALF_W0, CarDimensions.SEAT_CUSHION_HALF_W1, t)
		var bw := CarDimensions.SEAT_BOLSTER_W
		var row: Array = []
		for c: Vector2 in [
			Vector2(-hw, CarDimensions.SEAT_BOLSTER_LIFT),
			Vector2(-hw + bw, 0.006),
			Vector2(-0.070, 0.0),
			Vector2(0.070, 0.0),
			Vector2(hw - bw, 0.006),
			Vector2(hw, CarDimensions.SEAT_BOLSTER_LIFT),
		]:
			row.append(Vector3(cx + c.x, y + c.y, z))
		rows.append(row)
	SurfaceBuilder.grid(b, rows, 0)

# ---------------------------------------------------------------- 靠背

## 靠背：同样做成冠状面，侧翼向前鼓出来。
## 靠背是斜的（底部 z=0.150，顶部 z=0.215），所以每一排的高度不同。
func _build_backrest(b: SurfaceBuilder, side: float) -> void:
	var cx: float = side * CarDimensions.SEAT_X
	var rows: Array = []
	for i in range(6):
		var t := float(i) / 5.0
		var y := lerpf(CarDimensions.SEAT_BACK_Y0, CarDimensions.SEAT_BACK_Y1, t)
		var z := lerpf(CarDimensions.SEAT_BACK_Z0, CarDimensions.SEAT_BACK_Z1, t)
		var hw := lerpf(CarDimensions.SEAT_BACK_HALF_W0, CarDimensions.SEAT_BACK_HALF_W1, t)
		var bw := CarDimensions.SEAT_BOLSTER_W
		var row: Array = []
		for c: Vector2 in [
			Vector2(-hw, -CarDimensions.SEAT_BOLSTER_LEAN),
			Vector2(-hw + bw, -0.004),
			Vector2(-0.072, 0.0),
			Vector2(0.072, 0.0),
			Vector2(hw - bw, -0.004),
			Vector2(hw, -CarDimensions.SEAT_BOLSTER_LEAN),
		]:
			row.append(Vector3(cx + c.x, y, z + c.y))
		rows.append(row)
	SurfaceBuilder.grid(b, rows, 0)

## 靠背背面：把靠背做成有厚度的板，而不是一张纸片。
func _build_back_panel(b: SurfaceBuilder, side: float) -> void:
	var cx: float = side * CarDimensions.SEAT_X
	var rows: Array = []
	for i in range(3):
		var t := float(i) / 2.0
		var y := lerpf(CarDimensions.SEAT_BACK_Y0, CarDimensions.SEAT_BACK_Y1, t)
		var z := lerpf(CarDimensions.SEAT_BACK_Z0, CarDimensions.SEAT_BACK_Z1, t) + 0.030
		var hw := lerpf(CarDimensions.SEAT_BACK_HALF_W0, CarDimensions.SEAT_BACK_HALF_W1, t)
		rows.append([Vector3(cx - hw, y, z), Vector3(cx + hw, y, z)])
	SurfaceBuilder.grid(b, rows, 0)

# ---------------------------------------------------------------- 分缝

## 靠背分缝：竖向两道 + 横向一道，凹进皮面里。
## 有了这三道缝，靠背才从"一块板"变成"几块皮革拼起来的"。
func _build_back_seams(b: SurfaceBuilder, side: float) -> void:
	var cx: float = side * CarDimensions.SEAT_X
	var w := CarDimensions.SEAT_SEAM_W
	for sx: float in [-1.0, 1.0]:
		var x := cx + sx * CarDimensions.SEAT_SEAM_HALF_W
		var rows: Array = []
		for i in range(5):
			var t := float(i) / 4.0
			var y := lerpf(CarDimensions.SEAT_BACK_Y0 + 0.04, CarDimensions.SEAT_SEAM_TOP, t)
			var z := lerpf(CarDimensions.SEAT_BACK_Z0, CarDimensions.SEAT_BACK_Z1, t)
			rows.append([Vector3(x - w * 0.5, y, z + 0.002), Vector3(x + w * 0.5, y, z + 0.002)])
		SurfaceBuilder.grid(b, rows, 0)
	# 横向分缝
	var y := CarDimensions.SEAT_SEAM_Y
	var t := (y - CarDimensions.SEAT_BACK_Y0) / (CarDimensions.SEAT_BACK_Y1 - CarDimensions.SEAT_BACK_Y0)
	var z := lerpf(CarDimensions.SEAT_BACK_Z0, CarDimensions.SEAT_BACK_Z1, t)
	var hw := lerpf(CarDimensions.SEAT_BACK_HALF_W0, CarDimensions.SEAT_BACK_HALF_W1, t)
	var hrows: Array = []
	for dy: float in [w * 0.5, -w * 0.5]:
		var row: Array = []
		for i in range(7):
			var u := -1.0 + float(i) / 3.0
			row.append(Vector3(cx + u * hw, y + dy, z + 0.002))
		hrows.append(row)
	SurfaceBuilder.grid(b, hrows, 0)

## 侧翼上的缝线：一条浅色细线压在皮面上。
## 真车皮革的针脚是内饰"有做工"最直接的信号——再便宜的车也有。
func _build_stitches(b: SurfaceBuilder, side: float) -> void:
	var cx: float = side * CarDimensions.SEAT_X
	for sx: float in [-1.0, 1.0]:
		var rows: Array = []
		for i in range(5):
			var t := float(i) / 4.0
			var z := lerpf(CarDimensions.SEAT_CUSHION_Z0 + 0.03, CarDimensions.SEAT_CUSHION_Z1, t)
			var y := lerpf(CarDimensions.SEAT_CUSHION_Y0, CarDimensions.SEAT_CUSHION_Y1, t)
			var hw := lerpf(CarDimensions.SEAT_CUSHION_HALF_W0, CarDimensions.SEAT_CUSHION_HALF_W1, t)
			var x := cx + sx * (hw - CarDimensions.SEAT_BOLSTER_W - 0.010)
			rows.append([
				Vector3(x - 0.004, y + 0.007, z),
				Vector3(x + 0.004, y + 0.007, z),
			])
		SurfaceBuilder.grid(b, rows, 0)

# ---------------------------------------------------------------- 头枕

## 头枕：一块独立的软垫 + 两根金属杆。
## 头枕与靠背之间必须留出可见的间隙，否则就是"靠背上面鼓个包"。
func _build_headrest(side: float) -> void:
	var cx: float = side * CarDimensions.SEAT_X
	var pad := MeshInstance3D.new()
	pad.name = "Headrest"
	var pad_mesh := BoxMesh.new()
	pad_mesh.size = Vector3(
		CarDimensions.SEAT_HEADREST_HALF_W * 2.0,
		CarDimensions.SEAT_HEADREST_H,
		CarDimensions.SEAT_HEADREST_DEPTH
	)
	pad.mesh = pad_mesh
	pad.material_override = seat_material()
	pad.position = Vector3(cx, CarDimensions.SEAT_HEADREST_Y, CarDimensions.SEAT_HEADREST_Z)
	pad.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(pad)

	for sx: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.name = "HeadrestPost"
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = CarDimensions.SEAT_HEADREST_POST_R
		post_mesh.bottom_radius = CarDimensions.SEAT_HEADREST_POST_R
		post_mesh.height = 0.086
		post_mesh.radial_segments = 10
		post.mesh = post_mesh
		post.material_override = metal_trim_material()
		post.position = Vector3(
			cx + sx * CarDimensions.SEAT_HEADREST_POST_GAP,
			CarDimensions.SEAT_HEADREST_Y - CarDimensions.SEAT_HEADREST_H * 0.5 - 0.030,
			CarDimensions.SEAT_HEADREST_Z + 0.010
		)
		post.layers = CarDimensions.COCKPIT_RENDER_LAYER
		add_child(post)

# ---------------------------------------------------------------- 装配

## 由 CarBody 调用：装配本部件。
func build(scale: float = 1.0) -> void:
	var leather := SurfaceBuilder.new()     # 坐垫 / 靠背（皮面）
	var seam := SurfaceBuilder.new()       # 分缝（压到最暗）
	var stitch := SurfaceBuilder.new()     # 缝线（浅色）
	for side: float in [-1.0, 1.0]:
		_build_cushion(leather, side)
		_build_backrest(leather, side)
		_build_back_panel(leather, side)
		_build_back_seams(seam, side)
		_build_stitches(stitch, side)
		_build_headrest(side)

	_add("SeatLeather", leather, seat_material())
	_add("SeatSeams", seam, seam_material())
	_add("SeatStitch", stitch, stitch_material())

## 把一张 SurfaceBuilder 变成带材质的座舱网格
func _add(node_name: String, b: SurfaceBuilder, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = b.to_mesh(CarDimensions.EYE_POS, true)
	mi.material_override = mat
	mi.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(mi)
