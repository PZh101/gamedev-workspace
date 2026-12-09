class_name TrafficPath
extends RefCounted
## 交通车辆用的道路路径（纯数据，不创建节点、不参与渲染）。
##
## ## 为什么单独成文件
## 交通车按「沿路里程 + 横向偏移」定位，而不是按世界坐标乱跑：
## 这样闭环回绕、车道中心、跟车距离与碰撞矩形都能在同一套坐标里算，
## 也与 RoadContext 的「法线 = 路宽方向」约定保持一致。
##
## 数据来自 RoadSystem.get_baked_points()（与路面同一条中心线），
## 本类只做两件事：里程 ↔ 位置/切线/法线 的互查。

var _points: PackedVector3Array = PackedVector3Array()
var _cum: PackedFloat64Array = PackedFloat64Array()  # _cum[i] = 起点到点 i 的沿路长度
var _total: float = 0.0
var _last_idx: int = -1  # locate() 最近命中的路点索引（窗口化查询缓存）

func setup(points: PackedVector3Array) -> void:
	_points = points
	var n := points.size()
	_cum = PackedFloat64Array()
	_cum.resize(n + 1)
	_cum[0] = 0.0
	for i in range(n):
		_cum[i + 1] = _cum[i] + points[i].distance_to(points[(i + 1) % n])
	_total = _cum[n] if n > 0 else 0.0
	_last_idx = -1

func is_ready() -> bool:
	return _points.size() >= 3 and _total > 1.0

func total_length() -> float:
	return _total

## 把里程折回闭环内
func wrap_mileage(mileage: float) -> float:
	return fposmod(mileage, maxf(_total, 0.001))

## a - b，折算到 [-总长/2, 总长/2)：用于「谁在谁前面」的闭环判断
func signed_delta(a: float, b: float) -> float:
	var d := fposmod(a - b, maxf(_total, 0.001))
	if d >= _total * 0.5:
		d -= _total
	return d

## 里程处的局部坐标系：位置（中心线上）、切线（前进方向）、法线（路宽方向）
func frame_at(mileage: float) -> Dictionary:
	var n := _points.size()
	if n < 2:
		return {"point": Vector3.ZERO, "tangent": Vector3.FORWARD, "normal": Vector3.RIGHT}
	var m := wrap_mileage(mileage)
	var i := _segment_index(m)
	var seg_len := maxf(_cum[i + 1] - _cum[i], 0.0001)
	var t := clampf((m - _cum[i]) / seg_len, 0.0, 1.0)
	var p0 := _points[i]
	var p1 := _points[(i + 1) % n]
	var t0 := _tangent_at(i)
	var t1 := _tangent_at((i + 1) % n)
	var tangent := t0.lerp(t1, t).normalized()
	if tangent.length_squared() < 0.0001:
		tangent = t0
	return {
		"point": p0.lerp(p1, t),
		"tangent": tangent,
		"normal": Vector3(-tangent.z, 0.0, tangent.x),
	}

## 世界坐标 → 沿路里程 + 横向偏移（窗口化查询，车辆连续行驶时只扫邻近点）
func locate(world_pos: Vector3) -> Dictionary:
	var n := _points.size()
	if n == 0:
		return {"mileage": 0.0, "lateral": 0.0, "index": 0}
	var best_i := _nearest_index(world_pos)
	# 在最近点前后两段上投影，取更近的一段，得到连续里程（不随路点跳变）
	var best_mileage := _cum[best_i]
	var best_dist := INF
	var best_point := _points[best_i]
	for seg in [best_i - 1, best_i]:
		var s: int = posmod(seg, n)
		var a := _points[s]
		var b := _points[(s + 1) % n]
		var ab := b - a
		var len2 := ab.length_squared()
		var t := 0.0
		if len2 > 0.000001:
			t = clampf((world_pos - a).dot(ab) / len2, 0.0, 1.0)
		var proj := a + ab * t
		var d := world_pos.distance_squared_to(proj)
		if d < best_dist:
			best_dist = d
			best_point = proj
			best_mileage = _cum[s] + ab.length() * t
	var fr := frame_at(best_mileage)
	var normal: Vector3 = fr["normal"]
	return {
		"mileage": wrap_mileage(best_mileage),
		"lateral": (world_pos - best_point).dot(normal),
		"index": best_i,
	}

func _tangent_at(i: int) -> Vector3:
	var n := _points.size()
	var idx := posmod(i, n)
	var prev := _points[(idx - 1 + n) % n]
	var next := _points[(idx + 1) % n]
	var t := (next - prev).normalized()
	if t.length_squared() < 0.0001:
		t = Vector3.FORWARD
	return t

## 里程落在哪一段（_cum 单调递增 → 二分查找）
func _segment_index(mileage: float) -> int:
	var n := _points.size()
	var lo := 0
	var hi := n - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if _cum[mid] <= mileage:
			lo = mid
		else:
			hi = mid - 1
	return clampi(lo, 0, n - 1)

func _nearest_index(world_pos: Vector3) -> int:
	var n := _points.size()
	var best_i := 0
	var best_dist := INF
	if _last_idx >= 0:
		var window := 96  # ±96 点 ≈ ±288m，远大于单帧位移
		for k in range(-window, window + 1):
			var i := (_last_idx + k + n) % n
			var d := _points[i].distance_squared_to(world_pos)
			if d < best_dist:
				best_dist = d
				best_i = i
		if best_dist < 100.0 * 100.0:
			_last_idx = best_i
			return best_i
	for i in range(n):
		var d := _points[i].distance_squared_to(world_pos)
		if d < best_dist:
			best_dist = d
			best_i = i
	_last_idx = best_i
	return best_i
