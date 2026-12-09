class_name TrafficModel
extends RefCounted
## 交通车辆的外观构建器：只造几何，不含任何状态与判定。
##
## ## 职责边界
## `build(spec)` 是唯一入口：车型 spec 来自 `config/game_config.json` 的
## `traffic.vehicle_types`（length / width / height / color / model）。
##   · `model` 为空 → 用占位几何体（车身 + 座舱 + 四轮），尺寸按 spec 折算；
##   · `model` 指向存在的资源 → 实例化外部模型，按 AABB 缩放到 spec.length 并让底部贴地；
##     加载失败自动回退占位几何体，绝不让路上出现"空节点"。
## 后续换成低模时只需在 config 里填 model 路径，本文件不用改。
##
## 车身朝向约定与玩家车辆一致：车头朝 -Z，长度沿 Z，宽度沿 X，底部落在 y=0。

## 占位几何体的比例表（唯一数据源）：外观约定，不是玩家可调参数
const BODY_HEIGHT_RATIO := 0.58      # 车身盒高度 / 车高
const CABIN_HEIGHT_RATIO := 0.34     # 座舱盒高度 / 车高
const CABIN_LENGTH_RATIO := 0.52     # 座舱盒长度 / 车长
const CABIN_WIDTH_RATIO := 0.84      # 座舱盒宽度 / 车宽
const CABIN_OFFSET_RATIO := 0.06     # 座舱中心相对车身中心向后偏移 / 车长
const WHEEL_RADIUS_RATIO := 0.36     # 车轮半径 / 车高（夹在合理区间内）
const WHEEL_WIDTH_RATIO := 0.16      # 车轮宽度 / 车宽
const WHEEL_AXLE_RATIO := 0.31       # 前后轴距车身中心的距离 / 车长
const WHEEL_INSET_RATIO := 0.02      # 车轮相对车身侧面的内缩 / 车宽
const WHEEL_MIN_RADIUS := 0.28
const WHEEL_MAX_RADIUS := 0.55
const GROUND_CLEARANCE := 0.16       # 车身盒底面离地高度（米）
const TIRE_COLOR := Color(0.10, 0.10, 0.11)
const GLASS_COLOR := Color(0.16, 0.22, 0.28)
const MODEL_LAYER := 1

## 返回一个已挂好网格的 Node3D（原点 = 车辆中心、轮胎贴地）
static func build(spec: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "TrafficModel"
	var model_path := str(spec.get("model", ""))
	if not model_path.is_empty() and _build_imported(root, model_path, spec):
		return root
	_build_placeholder(root, spec)
	return root

static func _build_placeholder(root: Node3D, spec: Dictionary) -> void:
	var length := maxf(float(spec.get("length", 4.5)), 1.0)
	var width := maxf(float(spec.get("width", 1.85)), 0.6)
	var height := maxf(float(spec.get("height", 1.45)), 0.6)
	var paint := _color(spec.get("color", [0.72, 0.75, 0.8]))

	var body_h := height * BODY_HEIGHT_RATIO
	var wheel_r := clampf(height * WHEEL_RADIUS_RATIO, WHEEL_MIN_RADIUS, WHEEL_MAX_RADIUS)
	var body_y := GROUND_CLEARANCE + body_h * 0.5
	_add_box(root, "Body", Vector3(width, body_h, length),
		Vector3(0.0, body_y, 0.0), paint)

	var cabin_h := height * CABIN_HEIGHT_RATIO
	_add_box(root, "Cabin", Vector3(
			width * CABIN_WIDTH_RATIO, cabin_h, length * CABIN_LENGTH_RATIO),
		Vector3(0.0, GROUND_CLEARANCE + body_h + cabin_h * 0.5,
			length * CABIN_OFFSET_RATIO), GLASS_COLOR)

	var wheel_w := width * WHEEL_WIDTH_RATIO
	var axle := length * WHEEL_AXLE_RATIO
	var side := width * 0.5 - wheel_w * 0.5 - width * WHEEL_INSET_RATIO
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_box(root, "Wheel", Vector3(wheel_w, wheel_r * 2.0, wheel_r * 2.0),
				Vector3(sx * side, wheel_r, sz * axle), TIRE_COLOR)

## 外部模型：按 AABB 缩放到目标车长、水平居中、底部贴地；任何一步失败都回退占位几何体
static func _build_imported(root: Node3D, model_path: String, spec: Dictionary) -> bool:
	if not ResourceLoader.exists(model_path):
		push_warning("TrafficModel: 模型不存在，回退占位几何体: %s" % model_path)
		return false
	var scene := ResourceLoader.load(model_path) as PackedScene
	if scene == null:
		push_warning("TrafficModel: 资源不是 PackedScene，回退占位几何体: %s" % model_path)
		return false
	var inst := scene.instantiate() as Node3D
	if inst == null:
		push_warning("TrafficModel: 实例化失败，回退占位几何体: %s" % model_path)
		return false
	var aabb := _collect_aabb(inst, Transform3D.IDENTITY)
	if not _has_mesh(inst):
		push_warning("TrafficModel: 模型没有有效网格，回退占位几何体: %s" % model_path)
		inst.free()
		return false
	var target_length := maxf(float(spec.get("length", 4.5)), 1.0)
	var longest := maxf(maxf(aabb.size.x, aabb.size.z), 0.001)
	var scale := target_length / longest
	var center := aabb.get_center() * scale
	var offset := Vector3(-center.x, -aabb.position.y * scale, -center.z)
	inst.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale), offset)
	inst.name = "ImportedModel"
	_set_layers(inst, MODEL_LAYER)
	root.add_child(inst)
	return true

static func _collect_aabb(node: Node3D, parent_xform: Transform3D) -> AABB:
	var x := parent_xform * node.transform
	var out := AABB()
	var has := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out = x * mi.mesh.get_aabb()
			has = true
	for child in node.get_children():
		if child is Node3D:
			var child_aabb := _collect_aabb(child, x)
			if child_aabb.size.length_squared() > 0.0:
				out = child_aabb if not has else out.merge(child_aabb)
				has = true
	return out

static func _has_mesh(node: Node3D) -> bool:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return true
	for child in node.get_children():
		if child is Node3D and _has_mesh(child):
			return true
	return false

static func _set_layers(node: Node3D, layer: int) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).layers = layer
	for child in node.get_children():
		if child is Node3D:
			_set_layers(child, layer)

static func _add_box(parent: Node3D, node_name: String, size: Vector3,
		position: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = MODEL_LAYER
	mi.position = position
	parent.add_child(mi)

static func _color(value: Variant) -> Color:
	if value is Color:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Color(float(value[0]), float(value[1]), float(value[2]))
	return Color(0.72, 0.75, 0.8)
