class_name RoadContext
extends RefCounted
## 道路生成的共享上下文（纯数据，不创建节点、不参与渲染）。
##
## 路面、标线、桥梁、植被、地标、路牌全部从这里取**同一份**道路采样点与路宽。
## 这一点很关键：各组件如果各自算自己的"路基"，路基、标线、路牌就会各走各的，
## 出现标线浮空、路牌歪在路肩外的问题。集中在一处后，各组件只管"往路上放东西"。
##
## 组件之间不互相持有引用，只共享这份上下文，避免生成顺序变成隐式依赖。

## 沿路风景带（ScenicRoute 实例，纯数据模块）
var route
## 地形系统实例（地形高度 / 水面查询；地形生成完成后才可用）
var terrain

var _points: PackedVector3Array = PackedVector3Array()
var _road_width: float = 12.0
var _last_sample_idx := -1  # sample 最近命中的路点索引（窗口化查询缓存）

## 中心线烘焙完成后写入采样点与路宽
func set_points(points: PackedVector3Array, road_width: float) -> void:
	_points = points
	_road_width = road_width
	_last_sample_idx = -1

func points() -> PackedVector3Array:
	return _points

func road_width() -> float:
	return _road_width

## 沿路风景带是否可用（未启用时组件回退到全局植被规则）
func route_ready() -> bool:
	return route != null and route.is_ready()

## 采样点索引对应的沿路里程（bake 后点位近似等距）
func distance_at_index(i: int, n: int) -> float:
	return total_length() * float(i) / float(n)

## 闭环总长
func total_length() -> float:
	var total := 0.0
	var n := _points.size()
	for i in range(n):
		total += _points[i].distance_to(_points[(i + 1) % n])
	return total

## 某采样点的局部坐标系：切线（前进方向）、法线（路宽方向）
func frame_at(i: int) -> Dictionary:
	var n := _points.size()
	var idx := i % n
	var p: Vector3 = _points[idx]
	var prev: Vector3 = _points[(idx - 1 + n) % n]
	var next: Vector3 = _points[(idx + 1) % n]
	var tangent := (next - prev).normalized()
	var normal := Vector3(-tangent.z, 0.0, tangent.x)
	return {"point": p, "tangent": tangent, "normal": normal}

## 查询世界坐标处最近的路点（车辆沿闭环连续行驶 → 窗口化查询）
func sample(world_pos: Vector3) -> Dictionary:
	var n := _points.size()
	if n == 0:
		return {"point": Vector3.ZERO, "tangent": Vector3.FORWARD, "normal": Vector3.RIGHT, "lateral": 0.0}

	# 车辆沿闭环连续行驶，优先在上次命中点附近做窗口化查询（O(窗口) 而非 O(全量)）；
	# 窗口内离车仍很远（初始化/异常位移）时退回全量扫描兜底
	var best_i := 0
	var best_dist := INF
	if _last_sample_idx >= 0:
		var window := 96  # ±96 点 ≈ ±288m，远大于单帧位移（极速约 2m/帧）
		for k in range(-window, window + 1):
			var i := (_last_sample_idx + k + n) % n
			var d := _points[i].distance_squared_to(world_pos)
			if d < best_dist:
				best_dist = d
				best_i = i
		if best_dist < 100.0 * 100.0:
			_last_sample_idx = best_i
			return _sample_result(best_i, world_pos)

	for i in range(n):
		var d := _points[i].distance_squared_to(world_pos)
		if d < best_dist:
			best_dist = d
			best_i = i
	_last_sample_idx = best_i
	return _sample_result(best_i, world_pos)

func _sample_result(idx: int, world_pos: Vector3) -> Dictionary:
	var f := frame_at(idx)
	var p: Vector3 = f["point"]
	var normal: Vector3 = f["normal"]
	return {
		"point": p,
		"tangent": f["tangent"],
		"normal": normal,
		"lateral": (world_pos - p).dot(normal),
	}
