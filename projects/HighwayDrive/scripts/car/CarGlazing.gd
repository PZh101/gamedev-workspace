class_name CarGlazing
extends CarPart
## 玻璃：风挡 / 侧窗 / 后窗。
##
## 贴在温室框内的半透明玻璃。


## 玻璃网格
var glass: MeshInstance3D

func _build_glass() -> void:
	var b := SurfaceBuilder.new()

	# 风挡：从前围到风挡上沿，带一点外凸
	var ws_zs := [CarDimensions.COWL_Z, -0.95, -0.85, -0.75, -0.62, CarDimensions.HEADER_Z]
	var ws_rows: Array = []
	for z: float in ws_zs:
		var t := clampf((z - CarDimensions.COWL_Z) / (CarDimensions.HEADER_Z - CarDimensions.COWL_Z), 0.0, 1.0)
		var half := lerpf(0.745, 0.600, t)
		var base_y := lerpf(0.020, 0.450, t)
		var crown := CarDimensions.ROOF_CROWN * t
		var row: Array = []
		for i in range(9):
			var f := float(i) / 8.0
			var x := lerpf(-half, half, f)
			var y := base_y + crown * (1.0 - pow(absf(x) / half, 2.0))
			row.append(Vector3(x, y, z - 0.018 * sin(PI * f)))
		ws_rows.append(row)
	SurfaceBuilder.grid(b, ws_rows, 0)

	for side in [-1.0, 1.0]:
		# 前门侧窗：A 柱 → B 柱
		# 玻璃外缘必须**贴住温室边梁的内侧**（x ≈ half+0.026 = 0.626 附近），
		# 否则边梁会压在玻璃上，从外面看整块侧窗被车漆糊住。
		b.add_quad(
			Vector3(side * 0.738, 0.010, -1.005),
			Vector3(side * 0.622, 0.416, CarDimensions.HEADER_Z + 0.010),
			Vector3(side * 0.622, 0.414, CarDimensions.B_PILLAR_Z - 0.036),
			Vector3(side * 0.700, -0.004, CarDimensions.B_PILLAR_Z - 0.036),
			0)
		# 后侧窗：B 柱 → C 柱
		b.add_quad(
			Vector3(side * 0.700, -0.004, CarDimensions.B_PILLAR_Z + 0.036),
			Vector3(side * 0.622, 0.414, CarDimensions.B_PILLAR_Z + 0.036),
			Vector3(side * 0.618, 0.394, CarDimensions.ROOF_REAR_Z - 0.010),
			Vector3(side * 0.706, 0.002, 1.150),
			0)

	# 后窗
	var rw_rows: Array = []
	for z: float in [CarDimensions.ROOF_REAR_Z, 0.98, 1.10, 1.22, CarDimensions.DECK_Z]:
		var t := clampf((z - CarDimensions.ROOF_REAR_Z) / (CarDimensions.DECK_Z - CarDimensions.ROOF_REAR_Z), 0.0, 1.0)
		rw_rows.append([
			Vector3(-lerpf(0.585, 0.700, t), lerpf(0.418, 0.048, t), z),
			Vector3(lerpf(0.585, 0.700, t), lerpf(0.418, 0.048, t), z),
		])
	SurfaceBuilder.grid(b, rw_rows, 0)

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.16, 0.21, 0.29, 0.34)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.04
	glass_mat.metallic = 0.10
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	glass = MeshInstance3D.new()
	glass.name = "Glazing"
	glass.mesh = b.to_mesh(CarDimensions.CAR_CENTER, false)
	glass.material_override = glass_mat
	glass.layers = CarDimensions.COCKPIT_RENDER_LAYER
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)

# ---------------------------------------------------------------- 工具
## 车顶内衬高度随纵向变化

## 由 CarBody 调用：装配本部件
func build(scale: float = 1.0) -> void:
	_build_glass()
