class_name TerrainSignature
extends RefCounted
## 地形结构指纹（**纯 CPU 计算，不依赖渲染**）。
##
## ## 为什么需要它
## 地形重构要证明"行为完全不变"，光比截图不够——渲染层本身就有亚像素噪声，
## 同一份代码连跑两次截图也会有零点几个灰阶的差。指纹把地形的关键结构量
## 压成一行可比较的字符串：
##   · 三层噪声的 seed / frequency / octaves，以及固定坐标的采样值
##   · 全部关键配置量（尺寸 / 走廊 / 起伏 / 桥 / 河）
##   · 河流条数与逐条参数、总宽最大值
##   · 高度场固定步长抽样（9 位小数）
##   · 河道场四项抽样（距离 / 河床 / 全宽 / 水面半宽）
##   · 顶点色抽样与网格 / 水面规模
## 拆分前后逐项对比这一行字符串，即可判定行为是否漂移。
##
## ## 为什么放在独立文件
## 指纹需要同时适配"拆分前（单文件）"与"拆分后（组件化）"两种内部布局，
## 成员名完全不同。放在这里，两种布局都调用同一份实现，比较才有意义——
## 否则两份各自实现很容易在细节上分叉，比对就失去意义。
##
## ## 兼容两种布局的做法
## 统一用 `get_property_list()` 探测成员是否存在：拿到就用，没拿到就用
## 下一级来源（组件对象）。这样同一份代码既能读单文件版的 `_noise`，
## 也能读组件版的 `_noise.hills`。

## 高度场抽样所用的固定网格行（相对 301×301 标准网格的下标）
const H_ROWS: Array = [0, 40, 80, 120, 160, 200, 240, 280, 300]
## 高度场抽样所用的固定网格列
const H_COLS: Array = [0, 60, 120, 180, 240, 300]
## 噪声采样的固定坐标
const NOISE_PROBES: Array = [Vector2(0.0, 0.0), Vector2(100.5, -200.25), Vector2(3.0, 7.0)]
## 顶点色抽样所用的固定网格下标（顶点序号）
const COLOR_PROBES: Array = [0, 4513, 9026, 22656, 45302, 67958, 90599]

# ---------------------------------------------------------------- 成员探测

## 安全读取成员：存在则返回值，不存在返回 fallback（不会报 Invalid get index）
static func _prop(obj: Object, name: String, fallback: Variant = null) -> Variant:
	if obj == null:
		return fallback
	for p in obj.get_property_list():
		if str(p.get("name", "")) == name:
			return obj.get(name)
	return fallback

## 取出三层噪声（兼容单文件版直接持有 FastNoiseLite / 组件版持有 TerrainNoise）
static func _noises(terrain: Node) -> Dictionary:
	var holder: Object = _prop(terrain, "_noise")
	var hills: Object = null
	var mountains: Object = null
	var biome: Object = null
	if holder != null:
		hills = _prop(holder, "hills")
		mountains = _prop(holder, "mountains")
		biome = _prop(holder, "biome")
	if hills == null:
		hills = holder
	if mountains == null:
		mountains = _prop(terrain, "_mountain_noise")
	if biome == null:
		biome = _prop(terrain, "_biome_noise")
	return {"hills": hills, "mountains": mountains, "biome": biome}

## 取出高度场（兼容 _height_field / _heights.height_field）
static func _height_field(terrain: Node) -> PackedFloat32Array:
	var hf: Variant = _prop(terrain, "_height_field")
	if hf == null:
		var heights: Object = _prop(terrain, "_heights")
		hf = _prop(heights, "height_field")
	if hf == null:
		return PackedFloat32Array()
	return hf

## 取出网格边长（顶点/行数）
static func _grid_n(terrain: Node) -> int:
	var gn: Variant = _prop(terrain, "_grid_n")
	if gn == null:
		var heights: Object = _prop(terrain, "_heights")
		gn = _prop(heights, "grid_n")
	return int(gn) if gn != null else 0

## 取出河道场四项（兼容 _river_field_* / _rivers.vertex_*）
static func _river_field(terrain: Node) -> Dictionary:
	var out := {"dist": PackedFloat32Array(), "bed": PackedFloat32Array(),
		"full": PackedFloat32Array(), "water": PackedFloat32Array()}
	var src: Object = terrain
	var d: Variant = _prop(src, "_river_field_dist")
	if d == null:
		var rivers: Object = _prop(terrain, "_rivers")
		d = _prop(rivers, "vertex_dist")
		out["bed"] = _prop(rivers, "vertex_bed") if rivers != null else null
		out["full"] = _prop(rivers, "vertex_full") if rivers != null else null
		out["water"] = _prop(rivers, "vertex_water") if rivers != null else null
	else:
		out["bed"] = _prop(src, "_river_field_bed")
		out["full"] = _prop(src, "_river_field_full")
		out["water"] = _prop(src, "_river_field_water")
	out["dist"] = d if d != null else PackedFloat32Array()
	for k in ["bed", "full", "water"]:
		if out[k] == null:
			out[k] = PackedFloat32Array()
	return out

## 递归查找具名网格节点
static func _find_mesh(node: Node, mesh_name: String) -> MeshInstance3D:
	if node == null:
		return null
	for c in node.get_children():
		if c.name == mesh_name and c is MeshInstance3D:
			return c as MeshInstance3D
		var r := _find_mesh(c, mesh_name)
		if r != null:
			return r
	return null

## 取网格表面数组（顶点 / 法线 / 顶点色 / 索引）
static func _surface(mesh: MeshInstance3D) -> Array:
	if mesh == null or mesh.mesh == null:
		return []
	return mesh.mesh.surface_get_arrays(0)

# ---------------------------------------------------------------- 指纹

## 生成单行结构指纹（用于 TERRAIN_SIG）
static func compute(terrain: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for section in sections(terrain):
		parts.append(section)
	return " | ".join(parts)

## 生成逐项明细（用于 TERRAIN_DETAIL，每行一个可读标签）
static func detail_lines(terrain: Node) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var noise := _noises(terrain)
	for key in ["hills", "mountains", "biome"]:
		var n: FastNoiseLite = noise[key]
		if n == null:
			lines.append("noise.%s: <缺失>" % key)
			continue
		lines.append("noise.%s: seed=%d freq=%.9f octaves=%d gain=%.3f" % [
			key, n.seed, n.frequency, n.fractal_octaves, n.fractal_gain])
		for p in NOISE_PROBES:
			lines.append("noise.%s@(%s,%s) = %.9f" % [
				key, str(p.x), str(p.y), n.get_noise_2d(p.x, p.y)])
	for line in _config_lines():
		lines.append(line)
	for line in _river_lines():
		lines.append(line)
	var gn := _grid_n(terrain)
	lines.append("grid: n=%d verts=%d tris=%d" % [
		gn, gn * gn, maxi(gn - 1, 0) * maxi(gn - 1, 0) * 2])
	for line in _height_lines(terrain, gn):
		lines.append(line)
	for line in _river_field_lines(terrain, gn):
		lines.append(line)
	for line in _color_lines(terrain, _surface(_find_mesh(terrain, "TerrainMesh"))):
		lines.append(line)
	for line in _water_lines(terrain):
		lines.append(line)
	return lines

## 分段指纹（内部复用，逐段与明细版取同一批数据）
static func sections(terrain: Node) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var noise := _noises(terrain)

	# ---- 噪声 ----
	var noise_parts: PackedStringArray = PackedStringArray()
	for key in ["hills", "mountains", "biome"]:
		var n: FastNoiseLite = noise[key]
		if n == null:
			noise_parts.append("%s=<缺失>" % key)
			continue
		noise_parts.append("%s{s=%d,f=%.9f,o=%d}" % [
			key, n.seed, n.frequency, n.fractal_octaves])
		for p in NOISE_PROBES:
			noise_parts.append("%s@%s,%.9f" % [key, str(p), n.get_noise_2d(p.x, p.y)])
	out.append("noise[" + ",".join(noise_parts) + "]")

	# ---- 配置 ----
	out.append("cfg[" + ",".join(_config_pairs()) + "]")

	# ---- 河流 ----
	out.append("rivers[" + ",".join(_river_pairs()) + "]")

	# ---- 网格规模 ----
	var gn := _grid_n(terrain)
	var surf := _surface(_find_mesh(terrain, "TerrainMesh"))
	var vcount := 0
	var tcount := 0
	if surf.size() > 0:
		var verts: Variant = surf[Mesh.ARRAY_VERTEX]
		var idx: Variant = surf[Mesh.ARRAY_INDEX]
		if verts is PackedVector3Array:
			vcount = (verts as PackedVector3Array).size()
		if idx is PackedInt32Array:
			tcount = (idx as PackedInt32Array).size() / 3
	out.append("grid[n=%d,verts=%d,tris=%d]" % [gn, vcount, tcount])

	# ---- 高度场抽样 ----
	out.append("heights[" + ",".join(_height_pairs(terrain, gn)) + "]")

	# ---- 河道场抽样 ----
	out.append("riverfield[" + ",".join(_river_field_pairs(terrain, gn)) + "]")

	# ---- 顶点色抽样 ----
	out.append("colors[" + ",".join(_color_pairs(terrain, surf)) + "]")

	# ---- 水面 ----
	var water := _find_mesh(terrain, "RiverWater")
	var wsurf := _surface(water)
	var wverts := 0
	var wtris := 0
	if wsurf.size() > 0:
		var wv: Variant = wsurf[Mesh.ARRAY_VERTEX]
		var wi: Variant = wsurf[Mesh.ARRAY_INDEX]
		if wv is PackedVector3Array:
			wverts = (wv as PackedVector3Array).size()
		if wi is PackedInt32Array:
			wtris = (wi as PackedInt32Array).size() / 3
	out.append("water[verts=%d,tris=%d]" % [wverts, wtris])
	return out

# ---------------------------------------------------------------- 配置 / 河流

## 关键配置量（键名与 TerrainConfig 读取的完全一致）
static func _config_pairs() -> PackedStringArray:
	return PackedStringArray([
		"size=%.3f" % float(ConfigManager.get_value("road", "ground_size", 2400.0)),
		"cell=%.3f" % float(ConfigManager.get_value("terrain", "cell_size", 20.0)),
		"inner=%.3f" % float(ConfigManager.get_value("terrain", "flatten_inner", 30.0)),
		"outer=%.3f" % float(ConfigManager.get_value("terrain", "flatten_outer", 70.0)),
		"gain_dist=%.3f" % float(ConfigManager.get_value("terrain", "hill_gain_distance", 500.0)),
		"flat_dist=%.3f" % float(ConfigManager.get_value("terrain", "flat_distance", 0.0)),
		"ring_radius=%.3f" % float(ConfigManager.get_value("road", "radius", 2000.0)),
		"field_step=%.3f" % float(ConfigManager.get_value("terrain", "distance_field_step", 48.0)),
		"hill_scale=%.3f" % float(ConfigManager.get_value("terrain", "height_scale", 26.0)),
		"mountain_scale=%.3f" % float(ConfigManager.get_value("terrain", "mountain_height", 85.0)),
		"mountain_power=%.3f" % float(ConfigManager.get_value("terrain", "mountain_power", 1.5)),
		"bridge_threshold=%.3f" % float(ConfigManager.get_value("bridge", "height_threshold", 6.0)),
		"bank_width=%.3f" % float(ConfigManager.get_value("terrain", "river_bank_width", 80.0)),
		"water_surface_lift=%.3f" % float(ConfigManager.get_value("terrain", "water_surface_lift", 0.12)),
		"noise_seed=%d" % int(ConfigManager.get_value("terrain", "noise_seed", 74321)),
		"noise_freq=%.9f" % float(ConfigManager.get_value("terrain", "noise_frequency", 0.0012)),
		"mountain_freq=%.9f" % float(ConfigManager.get_value("terrain", "mountain_frequency", 0.0007)),
	])

static func _config_lines() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p in _config_pairs():
		out.append("cfg." + p)
	return out

## 河流条数 / 逐条参数 / 总宽最大值
static func _river_pairs() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var cfgs: Array = ConfigManager.get_value("terrain", "rivers", [])
	out.append("count=%d" % cfgs.size())
	var max_full := 0.0
	for i in range(cfgs.size()):
		var c: Dictionary = cfgs[i]
		var full := float(c.get("full_width", 150.0))
		max_full = maxf(max_full, full)
		out.append("%d{type=%s,cross=%s,center=%.6f,wiggle_amp=%.3f,wiggle_count=%d,phase=%.6f,bed_base=%.3f,bed_amp=%.3f,full=%.3f,water_half=%.3f}" % [
			i, str(c.get("type", "")), str(c.get("cross_axis", "")),
			float(c.get("center_ratio", 0.5)), float(c.get("wiggle_amp", 200.0)),
			int(c.get("wiggle_count", 2)), float(c.get("phase", 0.0)),
			float(c.get("bed_base", -5.0)), float(c.get("bed_amp", 3.0)),
			full, float(c.get("water_half_width", 12.0))])
	out.append("max_full_width=%.3f" % max_full)
	return out

static func _river_lines() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p in _river_pairs():
		out.append("river." + p)
	return out

# ---------------------------------------------------------------- 高度 / 河道 / 颜色

## 高度场固定步长抽样（9 位小数，保留足够信息量做末位比对）
static func _height_pairs(terrain: Node, gn: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var hf := _height_field(terrain)
	if gn <= 0 or hf.size() == 0:
		out.append("<空>")
		return out
	for r in H_ROWS:
		var j := mini(int(r), gn - 1)
		for c in H_COLS:
			var i := mini(int(c), gn - 1)
			var idx := j * gn + i
			if idx < 0 or idx >= hf.size():
				continue
			out.append("%d,%d:%.9f" % [i, j, hf[idx]])
	return out

static func _height_lines(terrain: Node, gn: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var hf := _height_field(terrain)
	if gn <= 0 or hf.size() == 0:
		out.append("heights: <空>")
		return out
	for r in H_ROWS:
		var j := mini(int(r), gn - 1)
		for c in H_COLS:
			var i := mini(int(c), gn - 1)
			var idx := j * gn + i
			if idx < 0 or idx >= hf.size():
				continue
			out.append("height[%d,%d] = %.9f" % [i, j, hf[idx]])
	return out

## 河道场四项抽样
static func _river_field_pairs(terrain: Node, gn: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var rf := _river_field(terrain)
	if gn <= 0:
		out.append("<空>")
		return out
	for r in H_ROWS:
		var j := mini(int(r), gn - 1)
		for c in H_COLS:
			var i := mini(int(c), gn - 1)
			var idx := j * gn + i
			var d: Variant = rf["dist"]
			if d == null or idx >= (d as PackedFloat32Array).size():
				continue
			out.append("%d,%d:d=%.6f,bed=%.6f,full=%.3f,water=%.3f" % [
				i, j,
				(rf["dist"] as PackedFloat32Array)[idx],
				(rf["bed"] as PackedFloat32Array)[idx],
				(rf["full"] as PackedFloat32Array)[idx],
				(rf["water"] as PackedFloat32Array)[idx]])
	return out

static func _river_field_lines(terrain: Node, gn: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var rf := _river_field(terrain)
	if gn <= 0:
		out.append("riverfield: <空>")
		return out
	for r in H_ROWS:
		var j := mini(int(r), gn - 1)
		for c in H_COLS:
			var i := mini(int(c), gn - 1)
			var idx := j * gn + i
			var d: Variant = rf["dist"]
			if d == null or idx >= (d as PackedFloat32Array).size():
				continue
			out.append("riverfield[%d,%d] dist=%.6f bed=%.6f full=%.3f water=%.3f" % [
				i, j,
				(rf["dist"] as PackedFloat32Array)[idx],
				(rf["bed"] as PackedFloat32Array)[idx],
				(rf["full"] as PackedFloat32Array)[idx],
				(rf["water"] as PackedFloat32Array)[idx]])
	return out

## 顶点色抽样（r,g,b,a 各 6 位小数）+ 色板关键参数
static func _color_pairs(terrain: Node, surf: Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var grass: Array = ConfigManager.get_value("terrain", "grass_colors", [])
	out.append("grass=%s" % str(grass))
	for key in ["dirt_color", "rock_color", "sand_color", "water_color"]:
		var v: Array = ConfigManager.get_value("terrain", key, [])
		out.append("%s=%s" % [key, str(v)])
	if surf.size() == 0:
		out.append("<空>")
		return out
	var colors: Variant = surf[Mesh.ARRAY_COLOR]
	if not (colors is PackedColorArray):
		out.append("<无颜色>")
		return out
	var ca: PackedColorArray = colors
	for p in COLOR_PROBES:
		var idx := int(p)
		if idx < 0 or idx >= ca.size():
			continue
		var c := ca[idx]
		out.append("%d:%.6f,%.6f,%.6f,%.6f" % [idx, c.r, c.g, c.b, c.a])
	return out

static func _color_lines(terrain: Node, surf: Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p in _color_pairs(terrain, surf):
		out.append("color." + p)
	return out

## 水面规模与边界
static func _water_lines(terrain: Node) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var water := _find_mesh(terrain, "RiverWater")
	var wsurf := _surface(water)
	if wsurf.size() == 0:
		out.append("water: <空>")
		return out
	var wv: Variant = wsurf[Mesh.ARRAY_VERTEX]
	var wi: Variant = wsurf[Mesh.ARRAY_INDEX]
	var wverts := 0
	var wtris := 0
	if wv is PackedVector3Array:
		wverts = (wv as PackedVector3Array).size()
	if wi is PackedInt32Array:
		wtris = (wi as PackedInt32Array).size() / 3
	out.append("water: verts=%d tris=%d" % [wverts, wtris])
	if wv is PackedVector3Array:
		var arr: PackedVector3Array = wv
		var mn := Vector3(INF, INF, INF)
		var mx := Vector3(-INF, -INF, -INF)
		for v in arr:
			mn = Vector3(minf(mn.x, v.x), minf(mn.y, v.y), minf(mn.z, v.z))
			mx = Vector3(maxf(mx.x, v.x), maxf(mx.y, v.y), maxf(mx.z, v.z))
		out.append("water.aabb.min = (%.4f, %.4f, %.4f)" % [mn.x, mn.y, mn.z])
		out.append("water.aabb.max = (%.4f, %.4f, %.4f)" % [mx.x, mx.y, mx.z])
	return out
