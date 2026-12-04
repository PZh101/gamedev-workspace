class_name RoadVegetation
extends RoadPart
## 路侧植被：乔木/灌木/岩石（build_trees）与草丛野花（build_scatter）。
##
## ## 为什么要分两批生成
## 树是"重几何"（每棵要树干 + 树冠多份网格），草花是"轻而多"（成千上万丛）。
## 分成两步生成，载入进度条才能分别告诉玩家"正在栽树"和"正在撒花"，
## 也让每一步的帧耗时可控。
##
## ## 随机流是分开的
## 树走 stream 0、草花走 stream 1，两条流各自独立播种。
## 这样调整草花的密度不会连带把整片树林的落点全部打乱——
## 每条流内部只要调用顺序不变，结果就完全可复现。

## 一次性建完乔木与草花。
## RoadSystem 实际分两个阶段调用（build_trees / build_scatter），
## 这样载入进度条能分别告诉玩家"正在栽树"和"正在撒花"，
## 也让每一步的帧耗时可控。
func build(ctx: RoadContext) -> void:
	build_trees(ctx)
	build_scatter(ctx)

## 沿路种树：按里程分桶，每（树种 × 风景段）合成一批实例
func build_trees(ctx: RoadContext) -> void:
	var n := ctx.points().size()
	if n < 3 or ctx.terrain == null:
		return

	var half := ctx.road_width() * 0.5
	var avg_step := ctx.total_length() / float(n)
	var step := maxi(1, int(round(ConfigManager.get_value("road", "tree_spacing", 25.0) / avg_step)))
	var rng := RoadRandom.make_rng(0)

	var base_skip := float(ConfigManager.get_value("scenery", "tree_skip_chance", 0.25))
	var lat_min := float(ConfigManager.get_value("scenery", "lateral_offset_min", 1.5))
	var lat_max := float(ConfigManager.get_value("scenery", "lateral_offset_max", 30.0))
	var scale_min := float(ConfigManager.get_value("scenery", "scale_min", 0.7))
	var scale_max := float(ConfigManager.get_value("scenery", "scale_max", 1.5))
	var default_weighted := _weighted_types(ConfigManager.get_value("scenery", "type_weights",
		{"pine": 3, "broadleaf": 3, "poplar": 2, "bush": 2, "rock": 1}))

	# 按里程段分桶：每段的树种、密度、树冠色板都不同，过渡带自动混合权重
	var placements := {}
	var i := 0
	while i < n:
		var info: Dictionary = {}
		if ctx.route_ready():
			info = ctx.route.sample(ctx.distance_at_index(i, n))
		var weighted: Array[String] = default_weighted
		var skip := base_skip
		if not info.is_empty():
			var w: Dictionary = info["tree_weights"]
			if not w.is_empty():
				weighted = _weighted_types(w)
			skip = clampf(base_skip + (1.0 - float(info["tree_density"])) * 0.55, 0.0, 0.95)
		var seg_index := int(info.get("index", 0))
		var palette: Variant = info.get("tree_palette", null)
		var f := ctx.frame_at(i)
		for side: float in [-1.0, 1.0]:
			if rng.randf() < skip:
				continue
			var offset := half + rng.randf_range(lat_min, lat_max)
			var base: Vector3 = f["point"] + f["normal"] * (side * offset)
			if ctx.terrain.is_water(base.x, base.z):
				continue
			var s := rng.randf_range(scale_min, scale_max)
			var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3(s, s, s))
			var xform := Transform3D(basis, Vector3(base.x, ctx.terrain.sample_height(base), base.z))
			var type: String = weighted[rng.randi() % weighted.size()]
			var key := "%s_%d" % [type, seg_index]
			if not placements.has(key):
				placements[key] = {"type": type, "palette": palette, "xforms": []}
			placements[key]["xforms"].append(xform)
		i += step + rng.randi_range(0, 2)

	# 每（树种 × 段）拼装占位几何体，树冠色板由风景段覆盖
	for key in placements:
		var entry: Dictionary = placements[key]
		var type: String = entry["type"]
		var spec: Dictionary = RoadConstants.TREE_SPECS[type]
		var xforms: Array = entry["xforms"]
		if xforms.is_empty():
			continue
		if spec["trunk"] != null:
			var t: Array = spec["trunk"]
			var trunk_mesh := CylinderMesh.new()
			trunk_mesh.top_radius = t[0]
			trunk_mesh.bottom_radius = t[1]
			trunk_mesh.height = t[2]
			var trunk_mat := StandardMaterial3D.new()
			trunk_mat.albedo_color = RoadConstants.TRUNK_COLOR
			_add_multimesh("Trees_%s_Trunk" % key, trunk_mesh, trunk_mat,
				_offset_xforms(xforms, float(t[2]) * 0.5))
		var crown: Dictionary = spec["crown"]
		var crown_colors: Array = crown["colors"]
		var pal: Variant = entry["palette"]
		if pal is Array and not (pal as Array).is_empty():
			crown_colors = pal
		var crown_buckets := {}
		for k in range(xforms.size()):
			var ci := k % crown_colors.size()
			if not crown_buckets.has(ci):
				crown_buckets[ci] = []
			crown_buckets[ci].append(xforms[k])
		for ci in crown_buckets:
			var c: Array = crown_colors[ci]
			var crown_mat := StandardMaterial3D.new()
			crown_mat.albedo_color = Color(c[0], c[1], c[2])
			_add_multimesh("Trees_%s_Crown%d" % [str(key), ci], _make_crown_mesh(crown),
				crown_mat, _offset_xforms(crown_buckets[ci], float(crown["y"])))

## 路侧草丛与野花散布，打破草地空旷感
func build_scatter(ctx: RoadContext) -> void:
	var n := ctx.points().size()
	if n < 3 or ctx.terrain == null:
		return

	var half := ctx.road_width() * 0.5
	var avg_step := ctx.total_length() / float(n)
	var rng := RoadRandom.make_rng(1)
	var step := maxi(1, int(round(float(ConfigManager.get_value("scenery", "tuft_spacing", 6.0)) / avg_step)))
	var lat_max := float(ConfigManager.get_value("scenery", "tuft_lateral_max", 18.0))
	var skip_chance := float(ConfigManager.get_value("scenery", "scatter_skip_chance", 0.35))
	var default_flower := float(ConfigManager.get_value("scenery", "flower_chance", 0.12))

	var tuft_buckets := {}
	var flower_buckets := {}
	var i := 0
	while i < n:
		var info: Dictionary = {}
		if ctx.route_ready():
			info = ctx.route.sample(ctx.distance_at_index(i, n))
		var flower_chance := default_flower
		var tint: Array = [1.0, 1.0, 1.0]
		if not info.is_empty():
			flower_chance = float(info["flower_chance"])
			tint = info["tuft_tint"]
		var seg_index := int(info.get("index", 0))
		var f := ctx.frame_at(i)
		for side: float in [-1.0, 1.0]:
			if rng.randf() < skip_chance:
				continue
			var offset := half + rng.randf_range(1.0, lat_max)
			var base: Vector3 = f["point"] + f["normal"] * (side * offset)
			if ctx.terrain.is_water(base.x, base.z):
				continue
			var s := rng.randf_range(0.6, 1.6)
			var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3(s, s, s))
			var xform := Transform3D(basis, Vector3(base.x, ctx.terrain.sample_height(base), base.z))
			var vi := rng.randi() % RoadConstants.TUFT_COLORS.size()
			var key := "%d_%d" % [seg_index, vi]
			if not tuft_buckets.has(key):
				tuft_buckets[key] = {"vi": vi, "tint": tint, "xforms": []}
			tuft_buckets[key]["xforms"].append(xform)
			if rng.randf() < flower_chance:
				var fi := rng.randi() % RoadConstants.FLOWER_COLORS.size()
				if not flower_buckets.has(fi):
					flower_buckets[fi] = []
				flower_buckets[fi].append(xform)
		i += step + rng.randi_range(0, 2)

	var tuft_mesh := CylinderMesh.new()
	tuft_mesh.top_radius = 0.02
	tuft_mesh.bottom_radius = 0.16
	tuft_mesh.height = 0.55
	for key in tuft_buckets:
		var entry: Dictionary = tuft_buckets[key]
		var c: Array = RoadConstants.TUFT_COLORS[int(entry["vi"])]
		var t: Array = entry["tint"]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(minf(c[0] * t[0], 1.0), minf(c[1] * t[1], 1.0), minf(c[2] * t[2], 1.0))
		_add_multimesh("GrassTufts_%s" % str(key), tuft_mesh, mat,
			_offset_xforms(entry["xforms"], 0.25))

	var flower_mesh := SphereMesh.new()
	flower_mesh.radius = 0.10
	flower_mesh.height = 0.20
	for fi in flower_buckets:
		var c: Array = RoadConstants.FLOWER_COLORS[fi]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(c[0], c[1], c[2])
		_add_multimesh("Flowers_%d" % fi, flower_mesh, mat,
			_offset_xforms(flower_buckets[fi], 0.35))

## 把权重表摊平成"每种树型按权重重复若干次"的数组，
## 之后用 randi() 直接索引即可——这是加权随机最省事也最快的写法。
func _weighted_types(weights: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if weights.is_empty():
		out.append("broadleaf")
		return out
	for type in weights:
		if not RoadConstants.TREE_SPECS.has(type):
			continue
		for w in range(maxi(1, int(weights[type]))):
			out.append(type)
	return out

## 按规格造树冠网格（圆锥 / 球 / 柱三种）
func _make_crown_mesh(crown: Dictionary) -> Mesh:
	match crown["shape"]:
		"cone":
			var m := CylinderMesh.new()
			m.top_radius = 0.0
			m.bottom_radius = crown["bottom_radius"]
			m.height = crown["height"]
			return m
		"sphere":
			var m := SphereMesh.new()
			m.radius = crown["radius"]
			m.height = crown["height"]
			return m
		"column":
			var m := CylinderMesh.new()
			m.top_radius = crown["top_radius"]
			m.bottom_radius = crown["bottom_radius"]
			m.height = crown["height"]
			return m
	return BoxMesh.new()

## 在实例变换基础上叠加部件的局部高度偏移（随实例缩放同步缩放）
func _offset_xforms(xforms: Array, y_offset: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for xf in xforms:
		out.append(xf * Transform3D(Basis(), Vector3(0.0, y_offset, 0.0)))
	return out
