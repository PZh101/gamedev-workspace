class_name TerrainHeightField
extends Node3D
## 高度场：野地高度（噪声丘陵 + 山脉遮罩 + 河流开凿）与地形网格顶点高度表。
##
## ## 为什么分成"野地高度"与"顶点高度表"两种
##   野地高度    任意坐标处的解析高度，供桥梁检测、植被贴地用；
##   顶点高度表  地形网格按格点算好的高度，供网格生成与双线性查表用。
## 两者算法一致但数据来源不同（前者实时查最近河流，后者查预计算的
## 顶点河流场）。混在一起就会出现"网格和查询接口高度对不上"的诡异问题，
## 所以这里明确分成两条路径，网格那条走顶点场，查询那条走解析计算。
##
## ## 为什么是节点而不是纯数据
## 网格生成要"按行分帧"摊到多帧执行（否则进关卡时一帧冻结），
## 而 `await get_tree().process_frame` 要求自身在场景树里。

## 分帧生成进度（0~1）与阶段文字，由 TerrainSystem 转发给载入页
signal progress(ratio: float, stage: String)

var cfg: TerrainConfig
var noise: TerrainNoise
var road: TerrainRoadField
var rivers: TerrainRiverField

var grid_n: int = 0
var heights: PackedFloat32Array = PackedFloat32Array()      ## 网格顶点最终高度（工作副本）
var height_field: PackedFloat32Array = PackedFloat32Array() ## 对外发布的高度表（查表取高）
var river_dists: PackedFloat32Array = PackedFloat32Array()  ## 顶点 -> 最近河流距离（着色用）
var road_dists: PackedFloat32Array = PackedFloat32Array()   ## 顶点 -> 距路距离（着色用）
var seg_ss: PackedFloat32Array = PackedFloat32Array()       ## 顶点 -> 沿路里程（风景带着色用）

static func create(c: TerrainConfig, n: TerrainNoise, r: TerrainRoadField, rv: TerrainRiverField) -> TerrainHeightField:
	var f := TerrainHeightField.new()
	f.cfg = c
	f.noise = n
	f.road = r
	f.rivers = rv
	return f

## 返回 Vector2(野地高度, 距最近河流距离)
func wild_and_river(x: float, z: float) -> Vector2:
	var dist_road := road.distance_at(x, z)
	# 路侧 flat_distance 内保持低平（让两侧风景可见），之后才逐渐抬升为丘陵/远山
	var gain := clampf((dist_road - cfg.flat_dist) / maxf(cfg.gain_dist, 1.0), 0.0, 1.0)
	var h := clampf((noise.hills.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0) * cfg.hill_scale * gain
	var m := clampf((noise.mountains.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0)
	h += pow(m, cfg.mountain_power) * cfg.mountain_scale * gain
	var river_dist := TerrainConstants.FAR_DISTANCE
	var riv := rivers.nearest(x, z)
	if not riv.is_empty():
		river_dist = riv["dist"]
		# smoothstep：谷地中心压到河床，边缘平滑过渡回野地
		var c := clampf(1.0 - riv["dist"] / riv["full"], 0.0, 1.0)
		c = c * c * (3.0 - 2.0 * c)
		h = lerpf(h, riv["bed_y"], c)
	return Vector2(h, river_dist)

## 不含道路走廊修正的"原始地形"高度（山脉 + 丘陵 + 河流开凿；桥梁检测用）
func wild_height(x: float, z: float) -> float:
	return wild_and_river(x, z).x

## 查询世界坐标处的地形高度（含道路走廊贴合与河流开凿；植被散布用）
## 地形网格已算好每个顶点的最终高度，这里直接双线性查表，避免每棵树/草丛
## 重新跑一遍噪声 + 河流近邻 + 距离场插值（原实现是植被生成卡顿的主因）。
func sample_height(world_pos: Vector3) -> float:
	if height_field.size() > 0 and grid_n > 1:
		var half := cfg.size * 0.5
		var u := clampf((world_pos.x + half) / cfg.cell, 0.0, float(grid_n - 1) - 0.001)
		var v := clampf((world_pos.z + half) / cfg.cell, 0.0, float(grid_n - 1) - 0.001)
		var i0 := int(floor(u))
		var j0 := int(floor(v))
		var fu := u - float(i0)
		var fv := v - float(j0)
		var n := grid_n
		var h00 := height_field[j0 * n + i0]
		var h10 := height_field[j0 * n + i0 + 1]
		var h01 := height_field[(j0 + 1) * n + i0]
		var h11 := height_field[(j0 + 1) * n + i0 + 1]
		return lerpf(lerpf(h00, h10, fu), lerpf(h01, h11, fu), fv)
	# 高度场未就绪时回退到解析计算（保持接口向后兼容）
	var wild := wild_and_river(world_pos.x, world_pos.z).x
	var dist := road.distance_at(world_pos.x, world_pos.z)
	if dist >= cfg.outer:
		return wild
	var t := maxf(road.flatten_factor(dist), road.smooth_bridge_at(world_pos.x, world_pos.z))
	if t >= 0.999:
		return wild
	return lerpf(road.channel_at(road.field_y, world_pos.x, world_pos.z, 0.0), wild, t)

## 计算地形网格的顶点高度表。
## chunk_rows > 0 时按行分帧摊到多帧，避免进入关卡时一帧内同步生成全部世界。
func build_grid(chunk_rows: int) -> void:
	var n := int(cfg.size / cfg.cell) + 1
	var half := cfg.size * 0.5
	var count := n * n
	rivers.build_vertex_field(n, half, cfg.cell)
	progress.emit(0.15, "起伏与河谷")
	grid_n = n
	heights.resize(count)
	# 一次遍历同时缓存顶点色所需的中间量，避免第二遍重复跑噪声/河流近邻/距离场
	river_dists.resize(count)
	road_dists.resize(count)
	seg_ss.resize(count)

	for j in range(n):
		var z := -half + float(j) * cfg.cell
		for i in range(n):
			var x := -half + float(i) * cfg.cell
			var idx := j * n + i
			var dist := road.distance_at(x, z)
			var gain := clampf((dist - cfg.flat_dist) / maxf(cfg.gain_dist, 1.0), 0.0, 1.0)
			var h := clampf((noise.hills.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0) * cfg.hill_scale * gain
			var m := clampf((noise.mountains.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0)
			h += pow(m, cfg.mountain_power) * cfg.mountain_scale * gain
			var rd := rivers.vertex_dist[idx]
			if rd < TerrainConstants.FAR_DISTANCE:
				var c := clampf(1.0 - rd / maxf(rivers.vertex_full[idx], 1.0), 0.0, 1.0)
				c = c * c * (3.0 - 2.0 * c)
				h = lerpf(h, rivers.vertex_bed[idx], c)
			if dist < cfg.outer:
				# 走廊内：把地形往路面高程压（桥位处让位，谷地穿桥下）
				var t := maxf(road.flatten_factor(dist), road.smooth_bridge_at(x, z))
				if t < 0.999:
					h = lerpf(road.channel_at(road.field_y, x, z, 0.0), h, t)
			heights[idx] = h
			river_dists[idx] = rd
			road_dists[idx] = dist
			seg_ss[idx] = road.channel_at(road.field_s, x, z, -1.0)
		if chunk_rows > 0 and j > 0 and j % chunk_rows == 0:
			progress.emit(0.15 + 0.45 * float(j) / float(n), "塑造地形起伏")
			await get_tree().process_frame

	# 高度场就绪后立刻发布（后续植被/地标生成用查表取高度）
	height_field = heights.duplicate()
