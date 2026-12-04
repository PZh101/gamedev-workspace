class_name CarDoorTrim
extends CarPart
## 门内饰板细节：扶手 / 储物袋 / 内饰门把手 / 扬声器网罩 / 腰线饰条。
##
## 真车门板从来不是一整块灰色塑料：它至少分四层——
##   上饰板（压一条缎面腰线）→ 扶手（横向凸起 + 下方储物袋）→
##   门把手（凹进去的拉手）→ 下饰板（踢脚护板 + 扬声器网罩）。
##
## 少了这几层，门板就是一块"灰板"，这是"内饰像散装"最容易被看出来的第二处。

# ---------------------------------------------------------------- 工具

## 由 x-y 截面轮廓沿 z 挤出一块板。
## 门板的扶手、储物袋、饰条都是"一个截面拉长"的形状，
## 用同一个函数出，形状改了不用改三处代码。
func _extrude(b: SurfaceBuilder, profile: Array, z0: float, z1: float, cap: bool = true) -> void:
	var a: Array = []
	var c: Array = []
	for p: Vector2 in profile:
		a.append(Vector3(p.x, p.y, z0))
		c.append(Vector3(p.x, p.y, z1))
	for i in range(profile.size()):
		var j := (i + 1) % profile.size()
		b.add_quad(a[i], a[j], c[j], c[i], 0)
	if cap:
		b.add_fan(a, 0, false)
		b.add_fan(c, 0, true)

## 左右镜像的截面（side = ±1）
func _mirror_profile(profile: Array, side: float) -> Array:
	var out: Array = []
	for p: Vector2 in profile:
		out.append(Vector2(p.x * side, p.y))
	return out

# ---------------------------------------------------------------- 扶手

## 门板扶手：一道横向凸起，前门后门各一段。
##
## 截面是"从门板里长出来的一条面包"：上表面略微外撇，
## 前缘圆钝地收到底，下缘再回到门板——这才像一条能搁手肘的扶手。
func _build_armrest(b: SurfaceBuilder, side: float) -> void:
	var profile := [
		Vector2(0.628, CarDimensions.DOOR_ARM_Y),
		Vector2(0.586, CarDimensions.DOOR_ARM_Y - 0.008),
		Vector2(CarDimensions.DOOR_ARM_X_IN, CarDimensions.DOOR_ARM_Y - 0.026),
		Vector2(CarDimensions.DOOR_ARM_X_IN - 0.004, CarDimensions.DOOR_ARM_BOTTOM + 0.012),
		Vector2(0.560, CarDimensions.DOOR_ARM_BOTTOM),
		Vector2(0.628, CarDimensions.DOOR_ARM_BOTTOM + 0.006),
	]
	for zr: Array in CarDimensions.DOOR_ARM_Z:
		_extrude(b, _mirror_profile(profile, side), zr[0], zr[1])

# ---------------------------------------------------------------- 储物袋

## 门板储物袋：扶手下方凹进去的一个袋子。
##
## 构造是"三面围合 + 一块底板"：朝车内敞开，深 84mm，
## 于是它有明确的阴影，读得出"这里能放东西"，而不是一道刻线。
func _build_pocket(b: SurfaceBuilder, side: float) -> void:
	var x_in := CarDimensions.DOOR_POCKET_X_IN
	var x_out := 0.628
	for zr: Array in CarDimensions.DOOR_POCKET_Z:
		var z0: float = zr[0]
		var z1: float = zr[1]
		# 前壁（朝车内）
		b.add_quad(
			Vector3(x_in * side, CarDimensions.DOOR_POCKET_TOP, z0),
			Vector3(x_in * side, CarDimensions.DOOR_POCKET_TOP, z1),
			Vector3(x_in * side, CarDimensions.DOOR_POCKET_BOTTOM, z1),
			Vector3(x_in * side, CarDimensions.DOOR_POCKET_BOTTOM, z0), 0)
		# 底板
		b.add_quad(
			Vector3(x_in * side, CarDimensions.DOOR_POCKET_BOTTOM, z0),
			Vector3(x_in * side, CarDimensions.DOOR_POCKET_BOTTOM, z1),
			Vector3(x_out * side, CarDimensions.DOOR_POCKET_BOTTOM, z1),
			Vector3(x_out * side, CarDimensions.DOOR_POCKET_BOTTOM, z0), 0)
		# 两侧端板
		for z: float in [z0, z1]:
			b.add_quad(
				Vector3(x_in * side, CarDimensions.DOOR_POCKET_TOP, z),
				Vector3(x_in * side, CarDimensions.DOOR_POCKET_BOTTOM, z),
				Vector3(x_out * side, CarDimensions.DOOR_POCKET_BOTTOM, z),
				Vector3(x_out * side, CarDimensions.DOOR_POCKET_TOP, z), 0)

# ---------------------------------------------------------------- 腰线饰条

## 门板上沿的缎面压条：一道贯穿前后门的亮饰条。
## 它把"上饰板"从"门板大面"里切出来，是门板层次感的主要来源。
func _build_belt_trim(b: SurfaceBuilder, side: float) -> void:
	var profile := [
		Vector2(CarDimensions.DOOR_TRIM_X, CarDimensions.DOOR_TRIM_Y - CarDimensions.DOOR_TRIM_H * 0.5),
		Vector2(CarDimensions.DOOR_TRIM_X - 0.010, CarDimensions.DOOR_TRIM_Y - CarDimensions.DOOR_TRIM_H * 0.5),
		Vector2(CarDimensions.DOOR_TRIM_X - 0.010, CarDimensions.DOOR_TRIM_Y + CarDimensions.DOOR_TRIM_H * 0.5),
		Vector2(CarDimensions.DOOR_TRIM_X, CarDimensions.DOOR_TRIM_Y + CarDimensions.DOOR_TRIM_H * 0.5),
	]
	_extrude(b, _mirror_profile(profile, side),
		CarDimensions.DOOR_TRIM_Z[0], CarDimensions.DOOR_TRIM_Z[1])

# ---------------------------------------------------------------- 门把手

## 内饰门把手：位置与 CarDetails 的外门把手对齐（同一组 z）。
##
## 做法是"凹进去的一个杯 + 一根横向拉手"：真车门把手不是外挂的方块，
## 而是嵌在门板凹槽里、只露出一条能勾手指的横杆。
func _build_handles(b: SurfaceBuilder, side: float) -> void:
	var x := CarDimensions.DOOR_HANDLE_X
	var y := CarDimensions.DOOR_HANDLE_Y
	for hz: float in CarDimensions.DOOR_HANDLE_Z:
		var hw := CarDimensions.DOOR_HANDLE_LEN * 0.5
		var hh := CarDimensions.DOOR_HANDLE_H * 0.5
		var d := CarDimensions.DOOR_HANDLE_CUP_D
		# 杯底：往门板里凹
		b.add_quad(
			Vector3((x + d) * side, y - hh, hz - hw),
			Vector3((x + d) * side, y - hh, hz + hw),
			Vector3((x + d) * side, y + hh, hz + hw),
			Vector3((x + d) * side, y + hh, hz - hw), 0)
		# 杯的四壁
		for sz: float in [-1.0, 1.0]:
			b.add_quad(
				Vector3(x * side, y - hh, hz + sz * hw),
				Vector3((x + d) * side, y - hh, hz + sz * hw),
				Vector3((x + d) * side, y + hh, hz + sz * hw),
				Vector3(x * side, y + hh, hz + sz * hw), 0)
		b.add_quad(
			Vector3(x * side, y + hh, hz - hw), Vector3(x * side, y + hh, hz + hw),
			Vector3((x + d) * side, y + hh, hz + hw), Vector3((x + d) * side, y + hh, hz - hw), 0)
		b.add_quad(
			Vector3(x * side, y - hh, hz - hw), Vector3(x * side, y - hh, hz + hw),
			Vector3((x + d) * side, y - hh, hz + hw), Vector3((x + d) * side, y - hh, hz - hw), 0)

## 门把手的横向拉杆：一条缎面小方条，从凹槽里探出来。
func _build_pull_bars(side: float) -> void:
	for hz: float in CarDimensions.DOOR_HANDLE_Z:
		var bar := MeshInstance3D.new()
		bar.name = "DoorPull"
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(
			CarDimensions.DOOR_HANDLE_OUT,
			CarDimensions.DOOR_HANDLE_H * 0.42,
			CarDimensions.DOOR_HANDLE_LEN * 0.78
		)
		bar.mesh = bar_mesh
		bar.material_override = metal_trim_material()
		bar.position = Vector3(
			side * (CarDimensions.DOOR_HANDLE_X - CarDimensions.DOOR_HANDLE_OUT * 0.5 + 0.006),
			CarDimensions.DOOR_HANDLE_Y,
			hz
		)
		bar.layers = CarDimensions.COCKPIT_RENDER_LAYER
		add_child(bar)

# ---------------------------------------------------------------- 扬声器

## 扬声器网罩：门板下部靠前的一枚圆网。
##
## 结构是"外圈压环 + 黑色网面 + 两圈同心压筋"——
## 只有一块黑圆片是"贴纸"，有了压环和压筋才像"装上去的喇叭罩"。
func _build_speakers() -> void:
	for side: float in [-1.0, 1.0]:
		var root := Node3D.new()
		root.name = "DoorSpeakerL" if side < 0.0 else "DoorSpeakerR"
		root.position = Vector3(
			side * CarDimensions.DOOR_SPEAKER_X,
			CarDimensions.DOOR_SPEAKER_Y,
			CarDimensions.DOOR_SPEAKER_Z
		)
		add_child(root)

		var face := MeshInstance3D.new()
		face.name = "SpeakerMesh"
		var face_mesh := CylinderMesh.new()
		face_mesh.top_radius = CarDimensions.DOOR_SPEAKER_R
		face_mesh.bottom_radius = CarDimensions.DOOR_SPEAKER_R
		face_mesh.height = 0.004
		face_mesh.radial_segments = 24
		face.mesh = face_mesh
		face.material_override = grille_material()
		face.rotation.z = deg_to_rad(90.0)
		face.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(face)

		for i in range(CarDimensions.DOOR_SPEAKER_RINGS + 1):
			var ring := MeshInstance3D.new()
			ring.name = "SpeakerRing%d" % i
			var ring_mesh := TorusMesh.new()
			var rr := CarDimensions.DOOR_SPEAKER_R - 0.004 - float(i) * 0.015
			ring_mesh.inner_radius = rr - 0.003
			ring_mesh.outer_radius = rr
			ring_mesh.rings = 16
			ring_mesh.ring_segments = 5
			ring.mesh = ring_mesh
			ring.material_override = knob_cap_material()
			ring.rotation.z = deg_to_rad(90.0)
			ring.position = Vector3(side * 0.004, 0.0, 0.0)
			ring.layers = CarDimensions.COCKPIT_RENDER_LAYER
			root.add_child(ring)

# ---------------------------------------------------------------- 窗台内立面

## 窗台内立面：侧窗下沿那条**内翻边**。
##
## 真车这一条是门框的内立面（深色塑料），把门板和玻璃接起来。
## 本模型的车漆是双面材质，门肩上那块漆面从车内是能看见的——
## 不盖住的话，从驾驶位斜着看副驾侧，就是一条突兀的**红色腰线**。
## 这里用一片贴着腰线、藏在侧窗玻璃边缘之内的深色立面把它挡住。
func _build_sill_flanges(b: SurfaceBuilder) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * CarDimensions.SILL_FLANGE_X
		var rows: Array = []
		for z: float in [CarDimensions.SILL_FLANGE_Z[0], -0.60, -0.20, 0.20, 0.60, CarDimensions.SILL_FLANGE_Z[1]]:
			var belt := CarDimensions.belt_at(z)
			rows.append([
				Vector3(x, belt + CarDimensions.SILL_FLANGE_BOTTOM, z),
				Vector3(x, belt + CarDimensions.SILL_FLANGE_TOP, z),
			])
		SurfaceBuilder.grid(b, rows, 0)

# ---------------------------------------------------------------- 装配

## 由 CarBody 调用：装配本部件。
func build(scale: float = 1.0) -> void:
	var panel := SurfaceBuilder.new()     # 扶手 / 储物袋 / 腰线饰条
	var cup := SurfaceBuilder.new()       # 门把手凹槽（压到最暗）
	var flange := SurfaceBuilder.new()    # 窗台内立面（挡住车漆腰线）
	for side: float in [-1.0, 1.0]:
		_build_armrest(panel, side)
		_build_pocket(panel, side)
		_build_belt_trim(panel, side)
		_build_handles(cup, side)
	_build_pull_bars(-1.0)
	_build_pull_bars(1.0)
	_build_speakers()
	_build_sill_flanges(flange)

	_add("DoorPanelTrim", panel, panel_material())
	_add("DoorHandleCup", cup, seam_material())
	_add("DoorSillFlange", flange, trim_material())

## 把一张 SurfaceBuilder 变成带材质的座舱网格
func _add(node_name: String, b: SurfaceBuilder, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = b.to_mesh(CarDimensions.EYE_POS, true)
	mi.material_override = mat
	mi.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(mi)
