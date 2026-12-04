extends Node3D

## 地形分帧生成进度（0~1）与阶段文字，RoadSystem 转发给载入页
signal terrain_progress(ratio: float, stage: String)
## 地形系统（v2）：程序化生成丰富地形，不依赖任何外部美术资源。
## - 基础丘陵：分形噪声（FastNoiseLite）
## - 高山：大尺度山脉遮罩噪声加权，部分地区隆起为高山
## - 河谷 / 峡谷：参数化河流曲线开凿谷地，峡谷为窄而深的变体；河面生成水体
## - 道路走廊：距路近处地形贴合路面高程（随道路起伏），形成路基/路堑
## - 桥位：路面下 Wild 地形落差超过阈值处，走廊自动让位（谷地+水体穿过桥下）
## 由 RoadSystem 持有，在道路曲线生成后调用 generate(road)。

const TERRAIN_Y_OFFSET := -0.06  # 略低于路面，避免与道路网格 z-fighting
const BUCKET_SIZE := 64.0        # 道路/河流采样点空间哈希网格边长（米）
const FAR_DISTANCE := 100000.0   # 距路超过 flatten_outer 后视为"远离道路"
const RIVER_STEPS := 220         # 每条河流的采样段数

var _size: float
var _cell: float
var _inner: float
var _outer: float
var _gain_dist: float
var _hill_scale: float
var _mountain_scale: float
var _mountain_power: float
var _field_step: float
var _bridge_threshold: float
var _bank_width: float
var _water_depth: float
var _noise: FastNoiseLite          # 基础丘陵
var _biome_noise: FastNoiseLite    # 草地色彩斑驳
var _mountain_noise: FastNoiseLite # 山脉遮罩
var _road_buckets: Dictionary = {}      # Vector2i -> Array[[x, z, y, idx]]
var _river_buckets: Dictionary = {}     # Vector2i -> Array[[x, z, bed_y, full, water_half]]
var _max_river_width := 0.0
var _field_dist: Dictionary = {}   # Vector2i -> float（距路水平距离场）
var _field_y: Dictionary = {}      # Vector2i -> float（最近路点高程场）
var _field_bridge: Dictionary = {} # Vector2i -> float（桥位标记场 0/1）
var _field_s: Dictionary = {}      # Vector2i -> float（最近路点沿路里程，风景带着色用）
var _road_s: PackedFloat32Array = PackedFloat32Array()  # 路点索引 -> 累计里程
var _river_field_dist := PackedFloat32Array()   # 地形顶点 -> 最近河流距离
var _river_field_bed := PackedFloat32Array()    # 地形顶点 -> 该处河床高程
var _river_field_full := PackedFloat32Array()   # 地形顶点 -> 该河流谷地全宽
var _river_field_water := PackedFloat32Array()  # 地形顶点 -> 该处水面半宽
var _height_field := PackedFloat32Array()       # 地形顶点最终高度（植被贴地直接查表）
var _grid_n := 0
var _route  # ScenicRoute 实例（可为 null，未启用时回退原色板）
var _flat_dist := 0.0             # 路侧保持低平开阔的距离
var _ring_radius := 2000.0        # 闭环公路半径（距离场覆盖外的解析兜底）
var _grass_colors: Array = []
var _dirt_color: Color
var _rock_color: Color
var _sand_color: Color
var _water_color: Color

## 生成入口（协程）：chunk_rows > 0 时把最重的地形网格按行分块摊到多帧，
## 避免进入关卡时一帧内同步生成全部世界造成明显冻结。
func generate(road: Node3D, route = null, chunk_rows := 0) -> void:
	var t0 := Time.get_ticks_msec()
	_route = route
	_load_config()
	_init_noise()
	var rivers := _load_rivers()
	terrain_progress.emit(0.02, "构建距离场")
	_build_road_buckets(road)
	_build_river_buckets(rivers)
	if chunk_rows > 0:
		await get_tree().process_frame
	_build_road_field(road)
	_build_river_water(rivers)
	terrain_progress.emit(0.1, "河谷与水面")
	if chunk_rows > 0:
		await get_tree().process_frame
	await _build_terrain_mesh(chunk_rows, rivers)
	terrain_progress.emit(1.0, "地形完成")
	DebugLogger.log_msg("地形生成完成：耗时 %d ms，边长 %.0fm，丘陵高差 %.0fm，山高 %.0fm，河流 %d 条" % [
		Time.get_ticks_msec() - t0, _size, _hill_scale, _mountain_scale, rivers.size()])

## 查询世界坐标处的地形高度（含道路走廊贴合与河流开凿；植被散布用）
## 地形网格已算好每个顶点的最终高度，这里直接双线性查表，避免每棵树/草丛
## 重新跑一遍噪声 + 河流近邻 + 距离场插值（原实现是植被生成卡顿的主因）。
func sample_height(world_pos: Vector3) -> float:
	if _height_field.size() > 0 and _grid_n > 1:
		var half := _size * 0.5
		var u := clampf((world_pos.x + half) / _cell, 0.0, float(_grid_n - 1) - 0.001)
		var v := clampf((world_pos.z + half) / _cell, 0.0, float(_grid_n - 1) - 0.001)
		var i0 := int(floor(u))
		var j0 := int(floor(v))
		var fu := u - float(i0)
		var fv := v - float(j0)
		var n := _grid_n
		var h00 := _height_field[j0 * n + i0]
		var h10 := _height_field[j0 * n + i0 + 1]
		var h01 := _height_field[(j0 + 1) * n + i0]
		var h11 := _height_field[(j0 + 1) * n + i0 + 1]
		return lerpf(lerpf(h00, h10, fu), lerpf(h01, h11, fu), fv)
	# 高度场未就绪时回退到解析计算（保持接口向后兼容）
	var wild := _wild_and_river(world_pos.x, world_pos.z).x
	var dist := _distance_at(world_pos.x, world_pos.z)
	if dist >= _outer:
		return wild
	var t := maxf(_flatten_factor(dist), _smooth_bridge_at(world_pos.x, world_pos.z))
	if t >= 0.999:
		return wild
	return lerpf(_channel_at(_field_y, world_pos.x, world_pos.z, 0.0), wild, t)

## 不含道路走廊修正的"原始地形"高度（山脉+丘陵+河流开凿；桥梁检测用）
func sample_wild_height(world_pos: Vector3) -> float:
	return _wild_and_river(world_pos.x, world_pos.z).x

## 该位置是否为桥位（道路跨河谷处，桥梁结构据此生成）
func is_bridge_at(x: float, z: float) -> bool:
	return _smooth_bridge_at(x, z) > 0.5

## 该位置是否为水面（植被避开水面）；生成期直接查预计算的河流场
func is_water(x: float, z: float) -> bool:
	if _river_field_dist.size() > 0 and _grid_n > 1:
		var half := _size * 0.5
		var i := clampi(int(round((x + half) / _cell)), 0, _grid_n - 1)
		var j := clampi(int(round((z + half) / _cell)), 0, _grid_n - 1)
		var idx := j * _grid_n + i
		return _river_field_dist[idx] < _river_field_water[idx]
	var riv := _nearest_river(x, z)
	return not riv.is_empty() and riv["dist"] < riv["water_half"]

# ---------------------------------------------------------------- 配置

func _load_config() -> void:
	_size = float(ConfigManager.get_value("road", "ground_size", 2400.0))
	_cell = float(ConfigManager.get_value("terrain", "cell_size", 20.0))
	_inner = float(ConfigManager.get_value("terrain", "flatten_inner", 30.0))
	_outer = float(ConfigManager.get_value("terrain", "flatten_outer", 70.0))
	_gain_dist = float(ConfigManager.get_value("terrain", "hill_gain_distance", 500.0))
	_flat_dist = float(ConfigManager.get_value("terrain", "flat_distance", 0.0))
	_ring_radius = float(ConfigManager.get_value("road", "radius", 2000.0))
	_hill_scale = float(ConfigManager.get_value("terrain", "height_scale", 26.0))
	_mountain_scale = float(ConfigManager.get_value("terrain", "mountain_height", 85.0))
	_mountain_power = float(ConfigManager.get_value("terrain", "mountain_power", 1.5))
	_field_step = float(ConfigManager.get_value("terrain", "distance_field_step", 48.0))
	_bridge_threshold = float(ConfigManager.get_value("bridge", "height_threshold", 6.0))
	_bank_width = float(ConfigManager.get_value("terrain", "river_bank_width", 80.0))
	_water_depth = float(ConfigManager.get_value("terrain", "water_depth", 2.0))
	_grass_colors = ConfigManager.get_value("terrain", "grass_colors", [
		[0.30, 0.50, 0.24], [0.44, 0.52, 0.26], [0.20, 0.40, 0.22]
	])
	var dirt: Array = ConfigManager.get_value("terrain", "dirt_color", [0.44, 0.37, 0.25])
	var rock: Array = ConfigManager.get_value("terrain", "rock_color", [0.42, 0.41, 0.40])
	var sand: Array = ConfigManager.get_value("terrain", "sand_color", [0.63, 0.56, 0.40])
	var water: Array = ConfigManager.get_value("terrain", "water_color", [0.16, 0.36, 0.52])
	_dirt_color = Color(dirt[0], dirt[1], dirt[2])
	_rock_color = Color(rock[0], rock[1], rock[2])
	_sand_color = Color(sand[0], sand[1], sand[2])
	_water_color = Color(water[0], water[1], water[2])

func _init_noise() -> void:
	var seed_val := int(ConfigManager.get_value("terrain", "noise_seed", 74321))
	_noise = _make_noise(seed_val,
		float(ConfigManager.get_value("terrain", "noise_frequency", 0.0012)), 4)
	_mountain_noise = _make_noise(seed_val + 202,
		float(ConfigManager.get_value("terrain", "mountain_frequency", 0.0007)), 3)
	_biome_noise = _make_noise(seed_val + 101, 0.0025, 2)

func _make_noise(seed_val: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_gain = 0.5
	return n

# ---------------------------------------------------------------- 河流

func _load_rivers() -> Array:
	var cfgs: Array = ConfigManager.get_value("terrain", "rivers", [
		{"type": "river", "cross_axis": "x", "center_ratio": 0.35, "wiggle_amp": 250.0,
			"wiggle_count": 2, "phase": 0.0, "bed_base": -5.0, "bed_amp": 3.0,
			"full_width": 170.0, "water_half_width": 14.0},
		{"type": "canyon", "cross_axis": "z", "center_ratio": 0.65, "wiggle_amp": 180.0,
			"wiggle_count": 3, "phase": 1.7, "bed_base": -8.0, "bed_amp": 5.0,
			"full_width": 80.0, "water_half_width": 10.0},
	])
	var half := _size * 0.5
	var rivers: Array = []
	for cfg in cfgs:
		var pts := PackedVector3Array()
		for s in range(RIVER_STEPS + 1):
			var t := float(s) / RIVER_STEPS
			var along := -half + t * _size
			var cross_center := (float(cfg.get("center_ratio", 0.5)) * 2.0 - 1.0) * half
			var wiggle := float(cfg.get("wiggle_amp", 200.0)) * sin(
				t * float(cfg.get("wiggle_count", 2)) * TAU + float(cfg.get("phase", 0.0)))
			var x := along
			var z := cross_center + wiggle
			if str(cfg.get("cross_axis", "x")) == "z":
				x = cross_center + wiggle
				z = along
			var bed := float(cfg.get("bed_base", -5.0)) + float(cfg.get("bed_amp", 3.0)) * sin(t * 7.0 + float(cfg.get("phase", 0.0)) * 2.0)
			pts.append(Vector3(x, bed, z))
		rivers.append({
			"points": pts,
			"full_width": float(cfg.get("full_width", 150.0)),
			"water_half": float(cfg.get("water_half_width", 12.0)),
		})
	return rivers

func _build_river_buckets(rivers: Array) -> void:
	for riv in rivers:
		var full: float = float(riv["full_width"])
		_max_river_width = maxf(_max_river_width, full)
		for p: Vector3 in riv["points"]:
			var key := Vector2i(int(floor(p.x / BUCKET_SIZE)), int(floor(p.z / BUCKET_SIZE)))
			if not _river_buckets.has(key):
				_river_buckets[key] = []
			_river_buckets[key].append([p.x, p.z, p.y, full, riv["water_half"]])

func _nearest_river(x: float, z: float) -> Dictionary:
	if _river_buckets.is_empty():
		return {}
	var span := int(ceil(_max_river_width / BUCKET_SIZE)) + 1
	var bx := int(floor(x / BUCKET_SIZE))
	var bz := int(floor(z / BUCKET_SIZE))
	var best_d := FAR_DISTANCE
	var best: Array = []
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var arr: Array = _river_buckets.get(Vector2i(bx + dx, bz + dz), [])
			for e in arr:
				var d := Vector2(e[0], e[1]).distance_to(Vector2(x, z))
				if d < best_d:
					best_d = d
					best = e
	if best_d > _max_river_width:
		return {}
	return {"dist": best_d, "bed_y": best[2], "full": best[3], "water_half": best[4]}

# ---------------------------------------------------------------- 野地高度

## 返回 Vector2(野地高度, 距最近河流距离)
func _wild_and_river(x: float, z: float) -> Vector2:
	var dist_road := _distance_at(x, z)
	# 路侧 flat_distance 内保持低平（让两侧风景可见），之后才逐渐抬升为丘陵/远山
	var gain := clampf((dist_road - _flat_dist) / maxf(_gain_dist, 1.0), 0.0, 1.0)
	var h := clampf((_noise.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0) * _hill_scale * gain
	var m := clampf((_mountain_noise.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0)
	h += pow(m, _mountain_power) * _mountain_scale * gain
	var river_dist := FAR_DISTANCE
	var riv := _nearest_river(x, z)
	if not riv.is_empty():
		river_dist = riv["dist"]
		var c := clampf(1.0 - riv["dist"] / riv["full"], 0.0, 1.0)
		c = c * c * (3.0 - 2.0 * c)
		h = lerpf(h, riv["bed_y"], c)
	return Vector2(h, river_dist)

# ---------------------------------------------------------------- 距离场

func _build_road_buckets(road: Node3D) -> void:
	var points: PackedVector3Array = road.get_baked_points()
	_road_s.resize(points.size())
	var acc := 0.0
	for i in range(points.size()):
		var p := points[i]
		if i > 0:
			acc += points[i].distance_to(points[i - 1])
		_road_s[i] = acc
		var key := Vector2i(int(floor(p.x / BUCKET_SIZE)), int(floor(p.z / BUCKET_SIZE)))
		if not _road_buckets.has(key):
			_road_buckets[key] = []
		_road_buckets[key].append([p.x, p.z, p.y, i])

## 计算道路距离场四通道（距离 / 路面高程 / 桥位标记 / 沿路里程），只算道路附近格子。
## 采用"按路点反向填充"：每个路点只更新周围少量格子，复杂度 O(路点数 × 邻域)，
## 取代旧实现"每个格子遍历 7×7 个空间桶逐个比较路点"的 O(格子数 × 桶 × 桶内点)。
func _build_road_field(road: Node3D) -> void:
	var points: PackedVector3Array = road.get_baked_points()
	var half := _size * 0.5
	var span := int(ceil((_outer + _field_step * 1.5) / _field_step))
	var best_dist := {}
	var best_idx := {}
	for idx in range(points.size()):
		var p := points[idx]
		var cx := int(round((p.x + half) / _field_step))
		var cz := int(round((p.z + half) / _field_step))
		for dx in range(-span, span + 1):
			var gx := cx + dx
			var wx := gx * _field_step - half
			for dz in range(-span, span + 1):
				var gz := cz + dz
				var wz := gz * _field_step - half
				var d := Vector2(p.x - wx, p.z - wz).length()
				var key := Vector2i(gx, gz)
				if not best_dist.has(key) or d < float(best_dist[key]):
					best_dist[key] = d
					best_idx[key] = idx

	for key in best_idx:
		var idx: int = best_idx[key]
		_field_dist[key] = best_dist[key]
		_field_y[key] = points[idx].y
		_field_s[key] = _road_s[idx]

	# 距离场就绪后再判定桥位：只在"路面跨过河谷/谷地"处建桥。
	# 否则普通上坡路段会因纵断面高差被误判为桥，路侧冒出成片灰色岩壁与桥墩。
	var bridge_flags := PackedFloat32Array()
	bridge_flags.resize(points.size())
	for i in range(points.size()):
		var wild := _wild_and_river(points[i].x, points[i].z).x
		var riv := _nearest_river(points[i].x, points[i].z)
		var near_valley := not riv.is_empty() and float(riv["dist"]) < float(riv["full"])
		bridge_flags[i] = 1.0 if (near_valley and (points[i].y - wild) > _bridge_threshold) else 0.0
	for key in best_idx:
		_field_bridge[key] = bridge_flags[int(best_idx[key])]

func _channel_at(field: Dictionary, x: float, z: float, missing: float) -> float:
	var half := _size * 0.5
	var m := int(_size / _field_step)
	var u := clampf((x + half) / _field_step, 0.0, float(m) - 0.001)
	var v := clampf((z + half) / _field_step, 0.0, float(m) - 0.001)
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
func _distance_at(x: float, z: float) -> float:
	var half := _size * 0.5
	var m := int(_size / _field_step)
	var u := clampf((x + half) / _field_step, 0.0, float(m) - 0.001)
	var v := clampf((z + half) / _field_step, 0.0, float(m) - 0.001)
	var i0 := int(floor(u))
	var j0 := int(floor(v))
	var d00 := float(_field_dist.get(Vector2i(i0, j0), -1.0))
	var d10 := float(_field_dist.get(Vector2i(i0 + 1, j0), -1.0))
	var d01 := float(_field_dist.get(Vector2i(i0, j0 + 1), -1.0))
	var d11 := float(_field_dist.get(Vector2i(i0 + 1, j0 + 1), -1.0))
	if d00 < 0.0 or d10 < 0.0 or d01 < 0.0 or d11 < 0.0:
		return absf(Vector2(x, z).length() - _ring_radius)
	var fu := u - float(i0)
	var fv := v - float(j0)
	return lerpf(lerpf(d00, d10, fu), lerpf(d01, d11, fu), fv)

func _smooth_bridge_at(x: float, z: float) -> float:
	var b := clampf(_channel_at(_field_bridge, x, z, 0.0), 0.0, 1.0)
	return b * b * (3.0 - 2.0 * b)

## 距路压平系数：inner 内为 0（贴合路面），outer 外为 1（全野地），中间 smoothstep 过渡
func _flatten_factor(dist: float) -> float:
	if dist <= _inner:
		return 0.0
	if dist >= _outer:
		return 1.0
	var t := (dist - _inner) / (_outer - _inner)
	return t * t * (3.0 - 2.0 * t)

# ---------------------------------------------------------------- 水体

func _build_river_water(rivers: Array) -> void:
	var half := _size * 0.5
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var vcount := 0
	for riv in rivers:
		var pts: PackedVector3Array = riv["points"]
		var hw: float = float(riv["water_half"])
		for s in range(RIVER_STEPS):
			var pm := (pts[s] + pts[s + 1]) * 0.5
			# 非桥位处道路路基穿过河道时跳过水面（避免水体穿入路基）
			if _distance_at(pm.x, pm.z) < _outer + 10.0 and _smooth_bridge_at(pm.x, pm.z) < 0.5:
				continue
			var t_dir := (pts[s + 1] - pts[s])
			t_dir.y = 0.0
			t_dir = t_dir.normalized()
			var n := Vector3(-t_dir.z, 0.0, t_dir.x)
			var y0 := pts[s].y + _water_depth
			var y1 := pts[s + 1].y + _water_depth
			vertices.append(Vector3(pts[s].x + n.x * hw, y0, pts[s].z + n.z * hw))
			vertices.append(Vector3(pts[s].x - n.x * hw, y0, pts[s].z - n.z * hw))
			vertices.append(Vector3(pts[s + 1].x + n.x * hw, y1, pts[s + 1].z + n.z * hw))
			vertices.append(Vector3(pts[s + 1].x - n.x * hw, y1, pts[s + 1].z - n.z * hw))
			var a := vcount
			indices.append(a); indices.append(a + 2); indices.append(a + 1)
			indices.append(a + 1); indices.append(a + 2); indices.append(a + 3)
			vcount += 4
	if vcount == 0:
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(_water_color.r, _water_color.g, _water_color.b, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.metallic = 0.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var water := MeshInstance3D.new()
	water.name = "RiverWater"
	water.mesh = mesh
	add_child(water)

# ---------------------------------------------------------------- 网格构建

## 预计算"每个地形顶点的最近河流信息"。旧实现里 9 万顶点各扫描 9×9 个空间桶
## （约 730 万次字典查询），是进入关卡卡顿的主因；这里按河流采样点反向填充一次即可。
func _build_river_field(n: int, half: float, rivers: Array) -> void:
	var count := n * n
	_river_field_dist.resize(count)
	_river_field_bed.resize(count)
	_river_field_full.resize(count)
	_river_field_water.resize(count)
	for k in range(count):
		_river_field_dist[k] = FAR_DISTANCE
		_river_field_bed[k] = 0.0
		_river_field_full[k] = 1.0
		_river_field_water[k] = 0.0
	var span := int(ceil(_max_river_width / _cell)) + 1
	for riv in rivers:
		var full := float(riv["full_width"])
		var water_half := float(riv["water_half"])
		for p: Vector3 in riv["points"]:
			var ci := int(round((p.x + half) / _cell))
			var cj := int(round((p.z + half) / _cell))
			for dj in range(-span, span + 1):
				var j := cj + dj
				if j < 0 or j >= n:
					continue
				var z := -half + float(j) * _cell
				for di in range(-span, span + 1):
					var i := ci + di
					if i < 0 or i >= n:
						continue
					var x := -half + float(i) * _cell
					var d := Vector2(p.x - x, p.z - z).length()
					if d > _max_river_width:
						continue
					var idx := j * n + i
					if d < _river_field_dist[idx]:
						_river_field_dist[idx] = d
						_river_field_bed[idx] = p.y
						_river_field_full[idx] = full
						_river_field_water[idx] = water_half

func _build_terrain_mesh(chunk_rows := 0, rivers: Array = []) -> void:
	var n := int(_size / _cell) + 1
	var half := _size * 0.5
	var count := n * n
	_build_river_field(n, half, rivers)
	terrain_progress.emit(0.15, "起伏与河谷")
	_grid_n = n
	var heights := PackedFloat32Array()
	heights.resize(count)
	# 一次遍历同时缓存顶点色所需的中间量，避免第二遍重复跑噪声/河流近邻/距离场
	var river_dists := PackedFloat32Array()
	river_dists.resize(count)
	var road_dists := PackedFloat32Array()
	road_dists.resize(count)
	var seg_ss := PackedFloat32Array()
	seg_ss.resize(count)

	for j in range(n):
		var z := -half + float(j) * _cell
		for i in range(n):
			var x := -half + float(i) * _cell
			var idx := j * n + i
			var dist := _distance_at(x, z)
			var gain := clampf((dist - _flat_dist) / maxf(_gain_dist, 1.0), 0.0, 1.0)
			var h := clampf((_noise.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0) * _hill_scale * gain
			var m := clampf((_mountain_noise.get_noise_2d(x, z) + 1.0) * 0.5, 0.0, 1.0)
			h += pow(m, _mountain_power) * _mountain_scale * gain
			var rd := _river_field_dist[idx]
			if rd < FAR_DISTANCE:
				var c := clampf(1.0 - rd / maxf(_river_field_full[idx], 1.0), 0.0, 1.0)
				c = c * c * (3.0 - 2.0 * c)
				h = lerpf(h, _river_field_bed[idx], c)
			if dist < _outer:
				var t := maxf(_flatten_factor(dist), _smooth_bridge_at(x, z))
				if t < 0.999:
					h = lerpf(_channel_at(_field_y, x, z, 0.0), h, t)
			heights[idx] = h
			river_dists[idx] = rd
			road_dists[idx] = dist
			seg_ss[idx] = _channel_at(_field_s, x, z, -1.0)
		if chunk_rows > 0 and j > 0 and j % chunk_rows == 0:
			terrain_progress.emit(0.15 + 0.45 * float(j) / float(n), "塑造地形起伏")
			await get_tree().process_frame

	# 高度场就绪后立刻发布（后续植被/地标生成用查表取高度）
	_height_field = heights.duplicate()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	for j in range(n):
		var z := -half + float(j) * _cell
		for i in range(n):
			var idx := j * n + i
			var h := heights[idx]
			var hl := heights[j * n + maxi(i - 1, 0)]
			var hr := heights[j * n + mini(i + 1, n - 1)]
			var hd := heights[maxi(j - 1, 0) * n + i]
			var hu := heights[mini(j + 1, n - 1) * n + i]
			var x := -half + float(i) * _cell
			vertices.append(Vector3(x, h + TERRAIN_Y_OFFSET, z))
			normals.append(Vector3(hl - hr, 2.0 * _cell, hd - hu).normalized())
			var slope := Vector2((hr - hl) / (2.0 * _cell), (hu - hd) / (2.0 * _cell)).length()
			colors.append(_terrain_color(Vector2(x, z), slope,
				river_dists[idx], road_dists[idx], seg_ss[idx]))
		if chunk_rows > 0 and j > 0 and j % chunk_rows == 0:
			terrain_progress.emit(0.6 + 0.35 * float(j) / float(n), "绘制地表色板")
			await get_tree().process_frame

	for j in range(n - 1):
		for i in range(n - 1):
			var a := j * n + i
			var b := j * n + i + 1
			var c := (j + 1) * n + i
			var d := (j + 1) * n + i + 1
			indices.append(a); indices.append(c); indices.append(b)
			indices.append(b); indices.append(c); indices.append(d)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)

	var ground := MeshInstance3D.new()
	ground.name = "TerrainMesh"
	ground.mesh = mesh
	add_child(ground)

# ---------------------------------------------------------------- 顶点色

func _terrain_color(pos: Vector2, slope: float, river_dist: float,
		road_dist: float, seg_s: float) -> Color:
	var b := _biome_noise.get_noise_2d(pos.x, pos.y)
	var base := _palette_color(_grass_colors, (b + 1.0) * 0.5)
	# 沿路风景带：路侧 600m 内按当前里程段的色板着色，行驶时两侧色彩随段变化
	if _route != null and _route.is_ready() and road_dist < 600.0 and seg_s >= 0.0:
		var info: Dictionary = _route.sample(seg_s)
		var pal: Array = info.get("ground", [])
		if not pal.is_empty():
			base = _palette_color(pal, (b + 1.0) * 0.5)
	if slope > 0.9:
		# 陡坡（峡谷崖壁/山路）露出岩石色
		base = base.lerp(_rock_color, clampf((slope - 0.9) / 0.6, 0.0, 1.0))
	elif b > 0.45:
		# 高值区夹杂泥土色斑块
		base = base.lerp(_dirt_color, clampf((b - 0.45) / 0.4, 0.0, 0.8))
	if river_dist < _bank_width:
		# 河岸沙土带
		base = base.lerp(_sand_color, clampf((_bank_width - river_dist) / (_bank_width * 0.5), 0.0, 0.85))
	return base

func _palette_color(palette: Array, t: float) -> Color:
	if palette.is_empty():
		return Color(0.3, 0.5, 0.24)
	if palette.size() == 1:
		var c: Array = palette[0]
		return Color(c[0], c[1], c[2])
	var k := clampf(t, 0.0, 0.999) * float(palette.size() - 1)
	var i := int(k)
	var c0: Array = palette[i]
	var c1: Array = palette[mini(i + 1, palette.size() - 1)]
	var f := k - float(i)
	return Color(lerpf(c0[0], c1[0], f), lerpf(c0[1], c1[1], f), lerpf(c0[2], c1[2], f))
