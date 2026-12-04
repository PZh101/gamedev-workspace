class_name TerrainRoadField
extends RefCounted
## 道路距离场：路点空间哈希 + 沿路里程 + 四通道 + 走廊压平系数。
##
## ## 四个通道分别是什么
##   距离(field_dist)  格子到最近路点的水平距离——走廊压平、植被散布用
##   高程(field_y)     最近路点的路面高程——让走廊两侧地形贴合路面起伏
##   桥位(field_bridge) 该格子是否属于"路面跨谷"的桥段（0/1）
##   里程(field_s)     最近路点的累计里程——沿路风景带按里程换色板用
##
## ## 为什么距离场用"按路点反向填充"
## 旧实现是"每个格子遍历 7×7 个空间桶逐个比较路点"，复杂度
## O(格子数 × 桶 × 桶内点)。改成每个路点只更新周围少量格子后，
## 复杂度降到 O(路点数 × 邻域)，生成时间大幅下降。

var cfg: TerrainConfig
var field_dist: Dictionary = {}    ## Vector2i -> 距路水平距离
var field_y: Dictionary = {}       ## Vector2i -> 最近路点路面高程
var field_bridge: Dictionary = {}  ## Vector2i -> 桥位标记（0/1）
var field_s: Dictionary = {}       ## Vector2i -> 最近路点沿路里程
var road_s: PackedFloat32Array = PackedFloat32Array()  ## 路点索引 -> 累计里程
var _nearest_idx: Dictionary = {}  ## Vector2i -> 最近路点索引（内部用）
var _buckets: Dictionary = {}      ## Vector2i -> Array[[x, z, y, idx]] 路点空间哈希

static func create(c: TerrainConfig) -> TerrainRoadField:
	var f := TerrainRoadField.new()
	f.cfg = c
	return f

## 把路点放进空间哈希，并算出每个路点的累计里程
func build_buckets(road: Node3D) -> void:
	var points: PackedVector3Array = road.get_baked_points()
	road_s.resize(points.size())
	var acc := 0.0
	for i in range(points.size()):
		var p := points[i]
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		road_s[i] = acc
		var key := Vector2i(int(floor(p.x / TerrainConstants.BUCKET_SIZE)),
			int(floor(p.z / TerrainConstants.BUCKET_SIZE)))
		if not _buckets.has(key):
			_buckets[key] = []
		_buckets[key].append([p.x, p.z, p.y, i])

## 计算距离 / 路面高程 / 沿路里程三个通道，只算道路附近的格子
func build_field(road: Node3D) -> void:
	var points: PackedVector3Array = road.get_baked_points()
	var half := cfg.size * 0.5
	var span := int(ceil((cfg.outer + cfg.field_step * 1.5) / cfg.field_step))
	var best_dist := {}
	var best_idx := {}
	for idx in range(points.size()):
		var p := points[idx]
		var cx := int(round((p.x + half) / cfg.field_step))
		var cz := int(round((p.z + half) / cfg.field_step))
		for dx in range(-span, span + 1):
			var gx := cx + dx
			var wx := gx * cfg.field_step - half
			for dz in range(-span, span + 1):
				var gz := cz + dz
				var wz := gz * cfg.field_step - half
				var d := Vector2(p.x - wx, p.z - wz).length()
				var key := Vector2i(gx, gz)
				if not best_dist.has(key) or d < float(best_dist[key]):
					best_dist[key] = d
					best_idx[key] = idx

	for key in best_idx:
		var idx: int = best_idx[key]
		field_dist[key] = best_dist[key]
		field_y[key] = points[idx].y
		field_s[key] = road_s[idx]
	_nearest_idx = best_idx

## 判定桥位：只在"路面跨过河谷 / 谷地"处建桥。
## 否则普通上坡路段会因纵断面高差被误判为桥，路侧冒出成片灰色岩壁与桥墩。
##
## 必须在距离场就绪之后才算：判定需要"距路距离"来压平野地高度，
## 而压平后的高度才是路面真正跨越的落差。
##
## wild_height / river_nearest 用 Callable 传入，是为了避免道路距离场与
## 高度场互相持有对方的类型（那会造成 GDScript 的循环引用解析错误）。
func build_bridges(road: Node3D, wild_height: Callable, river_nearest: Callable) -> void:
	var points: PackedVector3Array = road.get_baked_points()
	var bridge_flags := PackedFloat32Array()
	bridge_flags.resize(points.size())
	for i in range(points.size()):
		var wild: float = float(wild_height.call(points[i].x, points[i].z))
		var riv: Dictionary = river_nearest.call(points[i].x, points[i].z)
		var near_valley := not riv.is_empty() and float(riv["dist"]) < float(riv["full"])
		bridge_flags[i] = 1.0 if (near_valley and (points[i].y - wild) > cfg.bridge_threshold) else 0.0
	for key in _nearest_idx:
		field_bridge[key] = bridge_flags[int(_nearest_idx[key])]

## 在某个通道上做双线性插值（missing 为该通道缺失时的默认值）
func channel_at(field: Dictionary, x: float, z: float, missing: float) -> float:
	var half := cfg.size * 0.5
	var m := int(cfg.size / cfg.field_step)
	var u := clampf((x + half) / cfg.field_step, 0.0, float(m) - 0.001)
	var v := clampf((z + half) / cfg.field_step, 0.0, float(m) - 0.001)
	var i0 := int(floor(u))
	var j0 := int(floor(v))
	var fu := u - float(i0)
	var fv := v - float(j0)
	var d00 := float(field.get(Vector2i(i0, j0), missing))
	var d10 := float(field.get(Vector2i(i0 + 1, j0), missing))
	var d01 := float(field.get(Vector2i(i0, j0 + 1), missing))
	var d11 := float(field.get(Vector2i(i0 + 1, j0 + 1), missing))
	return lerpf(lerpf(d00, d10, fu), lerpf(d01, d11, fu), fv)

## 距路水平距离：走廊内用距离场插值，走廊外用闭环圆环解析近似。
## 兜底避免距离场未覆盖处被判为"离路无限远"，从而整片地形瞬间抬成高原墙。
func distance_at(x: float, z: float) -> float:
	var half := cfg.size * 0.5
	var m := int(cfg.size / cfg.field_step)
	var u := clampf((x + half) / cfg.field_step, 0.0, float(m) - 0.001)
	var v := clampf((z + half) / cfg.field_step, 0.0, float(m) - 0.001)
	var i0 := int(floor(u))
	var j0 := int(floor(v))
	var d00 := float(field_dist.get(Vector2i(i0, j0), -1.0))
	var d10 := float(field_dist.get(Vector2i(i0 + 1, j0), -1.0))
	var d01 := float(field_dist.get(Vector2i(i0, j0 + 1), -1.0))
	var d11 := float(field_dist.get(Vector2i(i0 + 1, j0 + 1), -1.0))
	if d00 < 0.0 or d10 < 0.0 or d01 < 0.0 or d11 < 0.0:
		return absf(Vector2(x, z).length() - cfg.ring_radius)
	var fu := u - float(i0)
	var fv := v - float(j0)
	return lerpf(lerpf(d00, d10, fu), lerpf(d01, d11, fu), fv)

## 桥位标记的平滑值（0~1）：桥与野地的过渡，避免地形在桥头出现折角
func smooth_bridge_at(x: float, z: float) -> float:
	var b := clampf(channel_at(field_bridge, x, z, 0.0), 0.0, 1.0)
	return b * b * (3.0 - 2.0 * b)

## 距路压平系数：inner 内为 0（贴合路面），outer 外为 1（全野地），中间 smoothstep 过渡
func flatten_factor(dist: float) -> float:
	if dist <= cfg.inner:
		return 0.0
	if dist >= cfg.outer:
		return 1.0
	var t := (dist - cfg.inner) / (cfg.outer - cfg.inner)
	return t * t * (3.0 - 2.0 * t)
