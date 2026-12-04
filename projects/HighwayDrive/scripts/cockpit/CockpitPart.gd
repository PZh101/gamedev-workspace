class_name CockpitPart
extends Node3D
## 座舱配件基类（仪表组 / 方向盘 / AR 提示 / 后视镜）。
##
## 与 `CarPart`（车身部件基类）遵循同一套约定：
##   · `build(vehicle)` 是唯一装配入口，由 CockpitCamera 按固定顺序调用；
##   · 组件自己创建 MeshInstance3D 并挂在自己身上，**不给车辆根节点 add_child**
##     ——这条规矩避免了 Godot "Parent node is busy setting up children" 的坑；
##   · 尺寸一律从 `CockpitDimensions` 读，位置与倾角从 config 读，
##     组件内部不写死数值。
##
## 与 `CarPart` 的区别：车身部件挂在 CarBody 下并随车身整体缩放，
## 而座舱配件挂在车辆根节点下、使用绝对车身坐标（驾驶位不随座舱缩放移动）。

## 由 CockpitCamera 调用。vehicle 是车辆根节点，用于取世界坐标。
var vehicle: Node3D

## 装配入口
func build(veh: Node3D) -> void:
	vehicle = veh
	_build()

## 子类实现：构造本配件的全部几何
func _build() -> void:
	push_error("%s 未实现 _build()" % get_script().resource_path)

## 快速创建一个带材质的 MeshInstance3D 子节点
func _mesh(name: String, mesh: Mesh, mat: StandardMaterial3D, layers: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.layers = layers
	add_child(mi)
	return mi

## 快速创建一个 Label3D 子节点（座舱内的数字与文字都用它）
func _label(name: String, font_size: int, pixel_size: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.name = name
	l.font_size = font_size
	l.pixel_size = pixel_size
	l.modulate = color
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(l)
	return l
