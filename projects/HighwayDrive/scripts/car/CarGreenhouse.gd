class_name CarGreenhouse
extends CarPart
## 温室框架：车顶外皮 + 前后风挡封边 + 车顶边梁 + A/B/C 柱 + 门肩。
##
## 组成一条连续闭合的框。框是车漆色，框内是玻璃，
## 于是从外面看是"一辆有窗的车"，从里面看是"一个封闭的舱"。


## 温室框架网格
var roof: MeshInstance3D

func _build_greenhouse() -> void:
	var b := SurfaceBuilder.new()
	var roof_zs := [CarDimensions.HEADER_Z, -0.20, 0.10, 0.45, CarDimensions.ROOF_REAR_Z]

	# --- 车顶外皮 ---
	var roof_rows: Array = []
	for z: float in roof_zs:
		var half := CarDimensions.roof_half(z)
		var row: Array = []
		for f: float in [-1.0, -0.85, -0.62, -0.34, 0.0, 0.34, 0.62, 0.85, 1.0]:
			var x := half * f
			row.append(Vector3(x, CarDimensions.roof_y(x, z), z))
		roof_rows.append(row)
	SurfaceBuilder.grid(b, roof_rows, 0)

	# --- 前风挡封边（把风挡顶端与车顶前缘焊死）---
	var ws_top: Array = []
	var roof_front: Array = []
	for f: float in [-1.0, -0.85, -0.62, -0.34, 0.0, 0.34, 0.62, 0.85, 1.0]:
		var x := CarDimensions.roof_half(CarDimensions.HEADER_Z) * f
		ws_top.append(Vector3(x, CarDimensions.roof_y(x, CarDimensions.HEADER_Z) - 0.020, CarDimensions.HEADER_Z))
		roof_front.append(Vector3(x, CarDimensions.roof_y(x, CarDimensions.HEADER_Z), CarDimensions.HEADER_Z))
	for i in range(ws_top.size() - 1):
		b.add_quad(ws_top[i], ws_top[i + 1], roof_front[i + 1], roof_front[i], 0)

	# --- 后风挡封边 ---
	var rw_top: Array = []
	var roof_rear: Array = []
	for f: float in [-1.0, -0.85, -0.62, -0.34, 0.0, 0.34, 0.62, 0.85, 1.0]:
		var x := CarDimensions.roof_half(CarDimensions.ROOF_REAR_Z) * f
		rw_top.append(Vector3(x, CarDimensions.roof_y(x, CarDimensions.ROOF_REAR_Z) - 0.020, CarDimensions.ROOF_REAR_Z))
		roof_rear.append(Vector3(x, CarDimensions.roof_y(x, CarDimensions.ROOF_REAR_Z), CarDimensions.ROOF_REAR_Z))
	for i in range(rw_top.size() - 1):
		b.add_quad(rw_top[i], rw_top[i + 1], roof_rear[i + 1], roof_rear[i], 0)

	for side in [-1.0, 1.0]:
		# --- 车顶边梁（门框上沿）：从车顶外皮边缘向外下方翻边 ---
		#
		# 边梁要向下延伸到门肩，车顶与车身之间才不会出现"浮板感"。
		# 真车从侧面看是：车顶外皮 → 边梁翻边 → 侧窗玻璃 → 门肩，
		# 这几件是连着的一条线。翻边角约 40°，让侧视轮廓有明确的转折。
		var rail_rows: Array = []
		for z: float in roof_zs:
			var half := CarDimensions.roof_half(z)
			var edge_y := CarDimensions.roof_y(half, z)
			# 外扩量收到 26mm：真车门框包边很窄，外扩太多会把侧窗玻璃挤没。
			rail_rows.append([
				Vector3(side * half, edge_y, z),
				Vector3(side * (half + 0.026), edge_y - 0.030, z),
			])
		SurfaceBuilder.grid(b, rail_rows, 0)

		# --- 边梁外翻的下延段：把车顶边缘接到门肩上 ---
		#
		# 这一段是"车顶不是浮板"的关键——它把温室和车身侧面连成闭合的框。
		# 但必须**窄**：真车的门框包边只有 40mm 左右高，
		# 做高了会把侧窗玻璃整片挡住，车身变成一整块红板。
		var drip_rows: Array = []
		for z: float in roof_zs:
			var half := CarDimensions.roof_half(z)
			var edge_y := CarDimensions.roof_y(half, z)
			drip_rows.append([
				Vector3(side * (half + 0.026), edge_y - 0.030, z),
				Vector3(side * (half + 0.022), edge_y - 0.062, z),
			])
		SurfaceBuilder.grid(b, drip_rows, 0)

		# --- A 柱：内轨贴着风挡侧缘，外轨向外让出柱宽 ---
		var a_in: Array = []
		var a_out: Array = []
		for z: float in [CarDimensions.COWL_Z, -0.78, CarDimensions.HEADER_Z]:
			var t := clampf((z - CarDimensions.COWL_Z) / (CarDimensions.HEADER_Z - CarDimensions.COWL_Z), 0.0, 1.0)
			var half := lerpf(0.745, 0.600, t)
			var y := lerpf(0.020, 0.450, t)
			a_in.append(Vector3(side * half, y, z))
			a_out.append(Vector3(side * (half + 0.048), y + 0.004, z))
		var a_rows: Array = []
		for i in range(a_in.size()):
			a_rows.append([a_in[i], a_out[i]])
		SurfaceBuilder.grid(b, a_rows, 0)

		# --- B 柱：把前后侧窗分开 ---
		# B 柱宽度收到 46mm，位置贴住玻璃内缘（x ≈ 0.622 往内）。
		# 柱太宽会从两侧吃掉侧窗面积，玻璃就只剩一条缝。
		SurfaceBuilder.grid(b, [
			[Vector3(side * 0.664, -0.010, CarDimensions.B_PILLAR_Z - 0.032), Vector3(side * 0.622, -0.010, CarDimensions.B_PILLAR_Z - 0.032)],
			[Vector3(side * 0.618, 0.430, CarDimensions.B_PILLAR_Z - 0.032), Vector3(side * 0.578, 0.430, CarDimensions.B_PILLAR_Z - 0.032)],
			[Vector3(side * 0.664, -0.010, CarDimensions.B_PILLAR_Z + 0.032), Vector3(side * 0.622, -0.010, CarDimensions.B_PILLAR_Z + 0.032)],
			[Vector3(side * 0.618, 0.430, CarDimensions.B_PILLAR_Z + 0.032), Vector3(side * 0.578, 0.430, CarDimensions.B_PILLAR_Z + 0.032)],
		], 0)

		# --- C 柱：车顶后角 → 后翼子板肩线 ---
		SurfaceBuilder.grid(b, [
			[Vector3(side * 0.585, 0.418, CarDimensions.ROOF_REAR_Z), Vector3(side * 0.640, 0.414, CarDimensions.ROOF_REAR_Z + 0.010)],
			[Vector3(side * 0.700, 0.006, 1.180), Vector3(side * 0.762, 0.014, 1.230)],
		], 0)

		# --- 门肩（窗台外沿）：把车身侧面与侧窗下沿连成一体 ---
		var shoulder_rows: Array = []
		for z: float in [-1.00, -0.60, -0.20, 0.20, 0.60, 0.98, 1.18]:
			var belt := CarDimensions.belt_at(z)
			shoulder_rows.append([
				Vector3(side * 0.840, belt - 0.006, z),
				Vector3(side * CarDimensions.GLASS_BOT_X, belt + 0.008, z),
			])
		SurfaceBuilder.grid(b, shoulder_rows, 0)

	roof = MeshInstance3D.new()
	roof.name = "Greenhouse"
	roof.mesh = b.to_mesh(CarDimensions.CAR_CENTER, false)
	roof.material_override = paint_material()
	roof.layers = 1
	add_child(roof)

## 由 CarBody 调用：装配本部件
func build(scale: float = 1.0) -> void:
	_build_greenhouse()
