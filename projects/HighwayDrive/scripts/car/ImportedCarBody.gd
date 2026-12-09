class_name ImportedCarBody
extends CarPart
## 导入车身：把外部 GLB 模型装配到车体坐标系，只做实例化 / 对齐 / 分层，不造几何。
##
## 设计约束：
##   · 尺寸与朝向全部来自 `config/game_config.json` 的 vehicle.imported_body，
##     本文件里的常量只是兜底；
##   · 模型按 AABB 自动居中（X/Z）并让轮胎触地面落在 CarDimensions.GROUND_Y，
##     让不同单位的 GLB 换进来后仍能与现有座舱、相机、路面高度对齐；
##   · 所有网格放在 BODY_RENDER_LAYER(4)：驾驶舱相机只看 1|2 层，
##     从车内不会看到导入模型的车身内壁；追尾 / 环视相机需要包含第 4 层。
##   · 加载失败或模型为空时 is_loaded() 返回 false，由 CarBody 回退程序化车身。

const DEFAULT_PATH := "res://assets/models/conceptcar_2011/conceptcar_2011.glb"
const DEFAULT_SCALE := 0.33
const DEFAULT_ROTATION_DEG := -90.0
const DEFAULT_TARGET_LENGTH := 4.10

var _loaded := false
var _aabb := AABB()
var _first := true
var _mesh_count := 0

## 是否成功实例化了导入模型。CarBody 据此决定是否回退程序化外观件。
func is_loaded() -> bool:
	return _loaded

func build(_scale: float = 1.0) -> void:
	var cfg := ConfigManager.get_value("vehicle", "imported_body", {}) as Dictionary
	if cfg == null:
		cfg = {}
	var path := str(cfg.get("path", DEFAULT_PATH))
	if not ResourceLoader.exists(path):
		push_warning("ImportedCarBody: 模型不存在，回退程序化车身: %s" % path)
		return
	var scene := ResourceLoader.load(path) as PackedScene
	if scene == null:
		push_warning("ImportedCarBody: 模型不是 PackedScene，回退程序化车身: %s" % path)
		return
	var inst := scene.instantiate() as Node3D
	if inst == null:
		push_warning("ImportedCarBody: 实例化失败，回退程序化车身: %s" % path)
		return

	_aabb = AABB()
	_first = true
	_mesh_count = 0
	_collect_aabb(inst, Transform3D.IDENTITY)
	if _mesh_count == 0 or _aabb.size.length() < 0.001:
		push_warning("ImportedCarBody: 模型没有有效网格，回退程序化车身: %s" % path)
		return

	var rot_deg := float(cfg.get("rotation_deg", DEFAULT_ROTATION_DEG))
	var rot := Basis(Vector3.UP, deg_to_rad(rot_deg))
	var model_scale := float(cfg.get("scale", DEFAULT_SCALE))
	if model_scale <= 0.0:
		model_scale = float(cfg.get("target_length", DEFAULT_TARGET_LENGTH)) / maxf(_aabb.size.x, 0.001)

	# AABB 八个角变换后的最低点：让轮胎触地面与游戏地面基准重合。
	var min_y := INF
	for i in range(8):
		var corner := Vector3(
			_aabb.position.x if (i & 1) == 0 else _aabb.position.x + _aabb.size.x,
			_aabb.position.y if (i & 2) == 0 else _aabb.position.y + _aabb.size.y,
			_aabb.position.z if (i & 4) == 0 else _aabb.position.z + _aabb.size.z
		)
		min_y = minf(min_y, (rot * (corner * model_scale)).y)

	var center := rot * (_aabb.get_center() * model_scale)
	var manual_offset := Vector3.ZERO
	var arr := cfg.get("offset", []) as Array
	if arr != null and arr.size() >= 3:
		manual_offset = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	var offset := Vector3(-center.x, CarDimensions.GROUND_Y - min_y, -center.z) + manual_offset

	inst.transform = Transform3D(rot.scaled(Vector3.ONE * model_scale), offset)
	_set_layers(inst, CarDimensions.BODY_RENDER_LAYER)
	inst.name = "ImportedModel"
	add_child(inst)
	_loaded = true

func _collect_aabb(n: Node3D, parent_xform: Transform3D) -> void:
	var x := parent_xform * n.transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			var b := x * mi.mesh.get_aabb()
			if _first:
				_aabb = b
				_first = false
			else:
				_aabb = _aabb.merge(b)
			_mesh_count += 1
	for c in n.get_children():
		if c is Node3D:
			_collect_aabb(c, x)

func _set_layers(n: Node3D, layer: int) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).layers = layer
	for c in n.get_children():
		if c is Node3D:
			_set_layers(c, layer)
