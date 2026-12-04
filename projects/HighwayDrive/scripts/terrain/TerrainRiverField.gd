class_name TerrainRiverField
extends RefCounted
## 河流：曲线生成 + 空间哈希 + 最近河流查询 + 顶点级河流场。
##
## ## 河流是参数化曲线，不是噪声
## 一条河由"中心线 + 谷地全宽 + 水面半宽 + 河床高程"描述；
## 峡谷（canyon）只是"更窄更深"的一组参数，走的是同一套代码。
## 曲线生成与"怎么查最近河流"是两件事，但二者共享同一份曲线数据，
## 所以放在同一个组件里，避免曲线在两个地方各存一份。
##
## ## 两种"最近河流"的查法
##   `nearest()`        任意坐标处查最近河流——给解析高度、桥位判定用；
##   `build_vertex_field()`  地形网格每个顶点一次性预计算——给网格生成用。
## 后者存在的原因：旧实现里 9 万顶点各扫描 9×9 个空间桶（约 730 万次字典
## 查询），是进入关卡卡顿的主因；改成"按河流采样点反向填充一次"后，
## 查询变成 O(1) 查表。

var rivers: Array = []          ## 每条：{points: PackedVector3Array, full_width, water_half}
var max_width: float = 0.0      ## 最宽谷地的全宽（决定哈希查询跨度）
var _buckets: Dictionary = {}   ## Vector2i -> Array[[x, z, bed_y, full, water_half]]

# ---- 顶点级河流场：地形网格每个顶点一份查询结果 ----
var vertex_dist: PackedFloat32Array = PackedFloat32Array()   ## 顶点 -> 最近河流距离
var vertex_bed: PackedFloat32Array = PackedFloat32Array()    ## 顶点 -> 该处河床高程
var vertex_full: PackedFloat32Array = PackedFloat32Array()   ## 顶点 -> 该河流谷地全宽
var vertex_water: PackedFloat32Array = PackedFloat32Array()  ## 顶点 -> 该处水面半宽

## 按配置生成全部河流曲线
static func create(cfg: TerrainConfig) -> TerrainRiverField:
	var f := TerrainRiverField.new()
	f._make_curves(cfg)
	return f

## 由参数生成每条河的中心线与河床高程
func _make_curves(cfg: TerrainConfig) -> void:
	var half := cfg.size * 0.5
	for rc in cfg.rivers:
		var pts := PackedVector3Array()
		for s in range(TerrainConstants.RIVER_STEPS + 1):
			var t := float(s) / TerrainConstants.RIVER_STEPS
			var along := -half + t * cfg.size
			var cross_center := (float(rc.get("center_ratio", 0.5)) * 2.0 - 1.0) * half
			# 蜿蜒：沿河方向的横向摆动，让河不是一条死板的直线
			var wiggle := float(rc.get("wiggle_amp", 200.0)) * sin(
				t * float(rc.get("wiggle_count", 2)) * TAU + float(rc.get("phase", 0.0)))
			var x := along
			var z := cross_center + wiggle
			if str(rc.get("cross_axis", "x")) == "z":
				x = cross_center + wiggle
				z = along
			# 河床沿程起伏，峡谷的下切更深
			var bed := float(rc.get("bed_base", -5.0)) + float(rc.get("bed_amp", 3.0)) * sin(
				t * 7.0 + float(rc.get("phase", 0.0)) * 2.0)
			pts.append(Vector3(x, bed, z))
		rivers.append({
			"points": pts,
			"full_width": float(rc.get("full_width", 150.0)),
			"water_half": float(rc.get("water_half_width", 12.0)),
		})

## 把所有河流采样点放进空间哈希，供最近河流查询
func build_buckets() -> void:
	for riv in rivers:
		var full: float = float(riv["full_width"])
		max_width = maxf(max_width, full)
		for p: Vector3 in riv["points"]:
			var key := Vector2i(int(floor(p.x / TerrainConstants.BUCKET_SIZE)),
				int(floor(p.z / TerrainConstants.BUCKET_SIZE)))
			if not _buckets.has(key):
				_buckets[key] = []
			_buckets[key].append([p.x, p.z, p.y, full, riv["water_half"]])

## 查某点最近的河流。返回 {dist, bed_y, full, water_half}；
## 附近没有河流（或超出最宽谷地）时返回空字典。
func nearest(x: float, z: float) -> Dictionary:
	if _buckets.is_empty():
		return {}
	var span := int(ceil(max_width / TerrainConstants.BUCKET_SIZE)) + 1
	var bx := int(floor(x / TerrainConstants.BUCKET_SIZE))
	var bz := int(floor(z / TerrainConstants.BUCKET_SIZE))
	var best_d := TerrainConstants.FAR_DISTANCE
	var best: Array = []
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var arr: Array = _buckets.get(Vector2i(bx + dx, bz + dz), [])
			for e in arr:
				var d := Vector2(e[0], e[1]).distance_to(Vector2(x, z))
				if d < best_d:
					best_d = d
					best = e
	if best_d > max_width:
		return {}
	return {"dist": best_d, "bed_y": best[2], "full": best[3], "water_half": best[4]}

## 预计算"每个地形顶点的最近河流信息"（按采样点反向填充，一次成型）
func build_vertex_field(n: int, half: float, cell: float) -> void:
	var count := n * n
	vertex_dist.resize(count)
	vertex_bed.resize(count)
	vertex_full.resize(count)
	vertex_water.resize(count)
	for k in range(count):
		vertex_dist[k] = TerrainConstants.FAR_DISTANCE
		vertex_bed[k] = 0.0
		vertex_full[k] = 1.0
		vertex_water[k] = 0.0
	var span := int(ceil(max_width / cell)) + 1
	for riv in rivers:
		var full := float(riv["full_width"])
		var water_half := float(riv["water_half"])
		for p: Vector3 in riv["points"]:
			var ci := int(round((p.x + half) / cell))
			var cj := int(round((p.z + half) / cell))
			for dj in range(-span, span + 1):
				var j := cj + dj
				if j < 0 or j >= n:
					continue
				var z := -half + float(j) * cell
				for di in range(-span, span + 1):
					var i := ci + di
					if i < 0 or i >= n:
						continue
					var x := -half + float(i) * cell
					var d := Vector2(p.x - x, p.z - z).length()
					if d > max_width:
						continue
					var idx := j * n + i
					if d < vertex_dist[idx]:
						vertex_dist[idx] = d
						vertex_bed[idx] = p.y
						vertex_full[idx] = full
						vertex_water[idx] = water_half
