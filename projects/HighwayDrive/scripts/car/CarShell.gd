class_name CarShell
extends CarPart
## 车身外壳：引擎盖 / 翼子板 / 车门 / 后备箱的连续蒙皮。
##
## 由断面表放样——每个 Z 站位给出车宽、底面高度、腰线高度，
## 相邻站位用四边形连成连续蒙皮，所以看不出拼装感。


## 车身外壳网格
var body: MeshInstance3D

func _build_exterior() -> void:
	var b := SurfaceBuilder.new()
	var n := CarDimensions.EXT_STATIONS.size()
	for i in range(n - 1):
		var s0: Dictionary = CarDimensions.EXT_STATIONS[i]
		var s1: Dictionary = CarDimensions.EXT_STATIONS[i + 1]
		var p0 := CarDimensions.ext_profile(s0)
		var p1 := CarDimensions.ext_profile(s1)
		for k in range(p0.size() - 1):
			# 顶面两段只在封顶站位之间生成：座舱段不封顶，留给风挡 / 车顶 / 后窗
			if k >= 4 and (not bool(s0["cap"]) or not bool(s1["cap"])):
				continue
			b.add_quad(p0[k], p0[k + 1], p1[k + 1], p1[k], 0)
			b.add_quad(CarDimensions.mirror(p0[k]), CarDimensions.mirror(p1[k]), CarDimensions.mirror(p1[k + 1]), CarDimensions.mirror(p0[k + 1]), 0)

	# 车头与车尾的端面封口，避免看到空壳内部
	cap_end(b, CarDimensions.EXT_STATIONS[0], true)
	cap_end(b, CarDimensions.EXT_STATIONS[n - 1], false)

	body = MeshInstance3D.new()
	body.name = "BodyShell"
	body.mesh = b.to_mesh(CarDimensions.CAR_CENTER, false)
	body.material_override = paint_material()
	body.layers = 1
	add_child(body)

## 车头 / 车尾端面：用断面轮廓多边形做扇形封口

func cap_end(b: SurfaceBuilder, s: Dictionary, front: bool) -> void:
	var p := CarDimensions.ext_profile(s)
	var loop: Array = []
	for pt: Vector3 in p:
		loop.append(pt)
	for i in range(p.size() - 2, 0, -1):
		loop.append(CarDimensions.mirror(p[i]))
	b.add_fan(loop, 3, front)

## 由 CarBody 调用：装配本部件
func build(scale: float = 1.0) -> void:
	_build_exterior()
