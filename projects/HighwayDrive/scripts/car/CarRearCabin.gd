class_name CarRearCabin
extends CarPart
## 后舱内饰：后排座椅靠背 + 行李厢盖板 + 后侧内饰板 + 后围板。
##
## 为什么必须单独成件：车身后半段在原模型里是**空的**——
## 前排座椅往后一路看过去就是行李厢的内壁，而那里刷的是车身红漆。
## 车漆是双面材质（为了让车顶从车内看也是漆面），
## 于是任何没被内饰盖住的地方，红漆都会从车里露出来：
## 回头看是一大片红，后视镜上半也是一片红。
##
## 真车这一段是"后排座椅 + 行李厢盖板 + 后侧内饰板 + 后围板"四层，
## 这里按同样的分工补齐，全部读 CarDimensions 的尺寸常量。

# ---------------------------------------------------------------- 后排靠背

## 后排靠背：一块向后倾的板 + 顶盖 + 侧面 + 前面。
##
## 之所以要"顶盖"：从后视镜与车外俯视看过去，靠背顶面是唯一能读出
## "这里有一张后排座椅"的表面，缺了它就只是一堵板。
func _build_bench(b: SurfaceBuilder) -> void:
	var back_rows: Array = []
	var front_rows: Array = []
	for t: float in [0.0, 0.5, 1.0]:
		var y := lerpf(CarDimensions.REAR_BENCH_BOTTOM, CarDimensions.REAR_BENCH_TOP, t)
		var z := lerpf(CarDimensions.REAR_BENCH_Z0, CarDimensions.REAR_BENCH_Z1, t)
		var back_row: Array = []
		var front_row: Array = []
		for f: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var x := f * CarDimensions.REAR_BENCH_HALF_W
			back_row.append(Vector3(x, y, z))
			front_row.append(Vector3(x, y, lerpf(CarDimensions.REAR_BENCH_Z0, CarDimensions.REAR_BENCH_Z1, t) - 0.055))
		back_rows.append(back_row)
		front_rows.append(front_row)
	SurfaceBuilder.grid(b, back_rows, 0)
	SurfaceBuilder.grid(b, front_rows, 0)
	# 顶盖：从靠背上沿往前盖出一条 55mm 宽的面
	SurfaceBuilder.grid(b, [
		[
			Vector3(-CarDimensions.REAR_BENCH_HALF_W, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z1),
			Vector3(0.0, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z1),
			Vector3(CarDimensions.REAR_BENCH_HALF_W, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z1),
		],
		[
			Vector3(-CarDimensions.REAR_BENCH_HALF_W, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z0 - 0.055),
			Vector3(0.0, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z0 - 0.055),
			Vector3(CarDimensions.REAR_BENCH_HALF_W, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z0 - 0.055),
		],
	], 0)
	# 两侧面：透过后侧窗能看到靠背的侧板
	for sx: float in [-1.0, 1.0]:
		var x := sx * CarDimensions.REAR_BENCH_HALF_W
		SurfaceBuilder.grid(b, [
			[Vector3(x, CarDimensions.REAR_BENCH_BOTTOM, CarDimensions.REAR_BENCH_Z0 - 0.055),
				Vector3(x, CarDimensions.REAR_BENCH_BOTTOM, CarDimensions.REAR_BENCH_Z0)],
			[Vector3(x, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z1 - 0.055),
				Vector3(x, CarDimensions.REAR_BENCH_TOP, CarDimensions.REAR_BENCH_Z1)],
		], 0)

# ---------------------------------------------------------------- 行李厢盖板

## 行李厢盖板：从后排靠背上沿一直铺到后窗下沿的一整块平面。
##
## 它是后舱的"地板 + 盖板"：真车这块叫后搁板，铺着地毯；
## 没有它，后视镜下半看到的就是行李厢的红漆内壁。
func _build_shelf(b: SurfaceBuilder) -> void:
	var rows: Array = []
	for t: float in [0.0, 0.35, 0.7, 1.0]:
		var z := lerpf(CarDimensions.REAR_SHELF_Z0, CarDimensions.REAR_SHELF_Z1, t)
		var y := lerpf(CarDimensions.REAR_SHELF_Y0, CarDimensions.REAR_SHELF_Y1, t)
		var row: Array = []
		for f: float in [-1.0, -0.45, 0.0, 0.45, 1.0]:
			row.append(Vector3(f * CarDimensions.REAR_SHELF_HALF_W, y, z))
		rows.append(row)
	SurfaceBuilder.grid(b, rows, 0)

# ---------------------------------------------------------------- 后侧板 / 后围板

## 后侧内饰板：门板之后、后窗之前那一段侧壁。
## 门内饰板只做到 z=0.96，后围这段原来没有任何内饰，
## 侧着身子往后看能看到车身蒙皮的内表面。
func _build_side_panels(b: SurfaceBuilder) -> void:
	for sx: float in [-1.0, 1.0]:
		var x := sx * CarDimensions.REAR_SIDE_X
		var rows: Array = []
		for z: float in [CarDimensions.REAR_SIDE_Z0, 0.60, 0.95, CarDimensions.REAR_SIDE_Z1]:
			var t := (z - CarDimensions.REAR_SIDE_Z0) / (CarDimensions.REAR_SIDE_Z1 - CarDimensions.REAR_SIDE_Z0)
			var y := lerpf(CarDimensions.REAR_SHELF_Y0, CarDimensions.REAR_SHELF_Y1, t)
			rows.append([
				Vector3(x, CarDimensions.FLOOR_Y, z),
				Vector3(x, y, z),
			])
		SurfaceBuilder.grid(b, rows, 0)

## 后围板：行李厢盖板之后那一堵板，把行李厢的红漆内壁彻底挡在车外。
func _build_bulkhead(b: SurfaceBuilder) -> void:
	var rows: Array = []
	for t: float in [0.0, 0.5, 1.0]:
		var y := lerpf(CarDimensions.FLOOR_Y, CarDimensions.REAR_BULKHEAD_TOP, t)
		var row: Array = []
		for f: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			row.append(Vector3(f * CarDimensions.REAR_SIDE_X, y, CarDimensions.REAR_BULKHEAD_Z))
		rows.append(row)
	SurfaceBuilder.grid(b, rows, 0)

# ---------------------------------------------------------------- 装配

## 由 CarBody 调用：装配本部件。
func build(scale: float = 1.0) -> void:
	var bench := SurfaceBuilder.new()     # 后排靠背（皮革）
	var shelf := SurfaceBuilder.new()     # 行李厢盖板（地毯）
	var wall := SurfaceBuilder.new()      # 后侧板 + 后围板（硬塑）
	_build_bench(bench)
	_build_shelf(shelf)
	_build_side_panels(wall)
	_build_bulkhead(wall)

	_add("RearBench", bench, seat_material())
	_add("RearShelf", shelf, carpet_material())
	_add("RearCabinWall", wall, trim_material())

## 把一张 SurfaceBuilder 变成带材质的座舱网格
func _add(node_name: String, b: SurfaceBuilder, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = b.to_mesh(CarDimensions.EYE_POS, true)
	mi.material_override = mat
	mi.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(mi)
