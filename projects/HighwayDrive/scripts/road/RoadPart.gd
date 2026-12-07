class_name RoadPart
extends Node3D
## 道路生成组件基类。
##
## ## 职责边界
## 每个组件只负责"往路上放某一种东西"（路面 / 桥梁 / 植被 / 地标 / 路牌）。
## 共享的路基采样点、路宽、风景带与地形引用统一从 RoadContext 取，
## 组件之间不互相持有引用——这样增删一个组件不会牵动其它组件。
##
## ## 约定（与 scripts/car/CarPart.gd 同一套规矩）
##   · `build(ctx)` 是唯一的装配入口，由 RoadSystem 按固定顺序调用；
##   · 组件自己创建 MeshInstance3D / MultiMeshInstance3D 并挂在自己身上，
##     不给父节点 add_child —— 这条规矩避免了 Godot
##     "Parent node is busy setting up children" 的坑；
##   · 尺寸与配色走 RoadConstants / config，生成逻辑里不写死数值。
##
## ## 为什么值得拆
## 早期 RoadSystem.gd 是一个千行文件：路面、桥梁、树木、草花、地标、路牌
## 全堆在一起。改一个树种权重要翻遍全文件，任何一次改动都可能意外动到
## 别的部件的随机序列。拆开后，"改路面"只动 RoadSurface，
## "换地标造型"只动 RoadLandmarks。

## 由 RoadSystem 调用，构造本部件的全部几何。
## 单阶段组件直接实现 build()；需要分阶段汇报载入进度的组件
## （如植被）另开 build_xxx() 入口，build() 则把各阶段串起来。
func build(_ctx: RoadContext) -> void:
	push_error("%s 未实现 build()" % get_script().resource_path)

## 批量实例化：把上千个同形实例压成一次 draw call。
## 节点挂在组件自己身上，不碰父节点。
func _add_multimesh(node_name: String, mesh: Mesh, mat: StandardMaterial3D, xforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in range(xforms.size()):
		mm.set_instance_transform(k, xforms[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)

## 设施引道变换：从路缘铺到设施中心的一块沥青面，消除"公路—草坪—停车区"的草带。
## 返回的 Basis 沿横向（路缘→设施）缩放为实际长度，配套网格用单位长度盒体即可；
## Z 轴对齐道路切线并带纵坡，引道与路面同平面。
func _access_driveway_xform(ctx: RoadContext, center: Vector3,
		width: float, thickness: float, top_offset: float) -> Transform3D:
	var info: Dictionary = ctx.sample(center)
	var p: Vector3 = info["point"]
	var normal: Vector3 = info["normal"]
	var tangent: Vector3 = info["tangent"]
	var lateral := float(info["lateral"])
	var half := ctx.road_width() * 0.5
	var side := 1.0 if lateral >= 0.0 else -1.0
	var x_axis := normal * side  # 指向设施一侧
	var z_axis := -tangent
	z_axis = (z_axis - x_axis * z_axis.dot(x_axis)).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	var b := Basis(x_axis, y_axis, z_axis)
	var overlap := 0.5  # 伸进路面半米，避免路缘接缝
	var length := maxf(absf(lateral) - half + overlap, 0.5)
	var mid := p + x_axis * (half - overlap + length * 0.5)
	mid.y += top_offset - thickness * 0.5
	return Transform3D(b.scaled(Vector3(length, 1.0, 1.0)), mid)
