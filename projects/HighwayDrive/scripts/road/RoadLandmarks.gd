class_name RoadLandmarks
extends RoadPart
## 沿路地标：按风景段布置的可欣赏景物（花田 / 村庄 / 湖泊 / 雪山 / 秋林 / 风车 / 石庭 / 宝塔）。
##
## ## 为什么要做地标
## 连续几公里的树林和草地看久了会腻。地标是"值得看一眼"的东西，
## 分布在风景段两侧，给玩家一个"那边有什么"的视觉锚点。
##
## ## 为什么要按"段"而不是按"里程"均匀撒
## ScenicRoute 已经把闭环切成若干风景段（森林 / 雪 / 峡谷 / 湖 / 村 …），
## 每个段自带地标类型与间距。地标跟着段走，才能保证"雪线那段是雪山、
## 湖边那段是湖"，而不是一整圈随机混着放。
##
## ## 几何为什么要攒到最后一起提交
## 每个地标由十几个部件组成（墙 + 屋顶 + 门 + 篱笆…）。
## 逐个部件 add_child 会产生上千次节点提交；这里按"部件类型"归并成
## 若干 MultiMesh，一次 draw call 画完一整类部件。

## 已放置的地标部件：key -> {mesh, mat, xforms}，攒到最后统一提交
var _landmark_parts: Dictionary = {}
## 同形状网格缓存：key -> Mesh，避免每个地标重复造网格
var _mesh_cache: Dictionary = {}

## 湖面水盘半径（米）：_lm_lake 与"湖面避让路面"共用同一数据源
const LAKE_WATER_RADIUS := 30.0
## 湖岸芦苇圈半径（米）
const LAKE_REED_RADIUS := 33.0
## 湖面几何距路面边缘的最小安全距离（米）
const LAKE_ROAD_CLEARANCE := 3.0

## 按风景段布置地标
func build(ctx: RoadContext) -> void:
	if not ctx.route_ready() or ctx.terrain == null:
		return
	var n := ctx.points().size()
	if n < 3:
		return
	var total := ctx.total_length()
	var half := ctx.road_width() * 0.5
	var lat_min := float(ConfigManager.get_value("scenic_route", "landmark_lateral_min", 26.0))
	var lat_max := float(ConfigManager.get_value("scenic_route", "landmark_lateral_max", 120.0))
	var density := maxf(float(ConfigManager.get_value("scenic_route", "landmark_density", 1.0)), 0.1)
	var rng := RoadRandom.make_rng(2)
	var placed := 0

	for seg in ctx.route.get_segments():
		var kind := str(seg["landmark"])
		if kind.is_empty():
			continue
		var spacing := float(seg["landmark_spacing"]) / density
		var count := maxi(1, int(floor(float(seg["length"]) / spacing)))
		for k in range(count):
			var s := float(seg["start"]) + (float(k) + 0.5) * float(seg["length"]) / float(count)
			var idx := int(fposmod(s, total) / total * float(n)) % n
			var f := ctx.frame_at(idx)
			for side: float in [-1.0, 1.0]:
				var offset := half + rng.randf_range(lat_min, lat_max)
				# 湖面水盘（半径 LAKE_WATER_RADIUS）与芦苇圈（半径 LAKE_REED_RADIUS）
				# 从地标中心向外展开：中心离路太近时水盘会直接压到路面。
				# 用 maxf 外推而不重新抽随机数，保证随机序列可复现。
				if kind == "lake":
					offset = maxf(offset, half + LAKE_REED_RADIUS + LAKE_ROAD_CLEARANCE)
				var base: Vector3 = f["point"] + f["normal"] * (side * offset)
				# 天然河道/桥位不放地标；湖畔段自带水面，允许靠近水体
				if kind != "lake" and ctx.terrain.is_water(base.x, base.z):
					continue
				base.y = ctx.terrain.sample_height(base)
				_place_landmark(kind, base, f["tangent"], side, rng)
				placed += 1

	_flush_landmark_parts()
	DebugLogger.log_msg("沿路地标生成完成：%d 处" % placed)

## 按类型分发到各地标造型（side：地标在道路哪一侧，+1 右 / -1 左）
func _place_landmark(kind: String, center: Vector3, tangent: Vector3, side: float,
		rng: RandomNumberGenerator) -> void:
	var yaw := atan2(tangent.x, -tangent.z)
	match kind:
		"flower_field": _lm_flower_field(center, yaw, rng)
		"village": _lm_village(center, yaw, rng)
		"lake": _lm_lake(center, yaw)
		"snow_peak": _lm_snow_peak(center, tangent, side, rng)
		"autumn_grove": _lm_grove(center, yaw, rng,
			[Color(0.86, 0.44, 0.12), Color(0.90, 0.66, 0.16), Color(0.70, 0.26, 0.12)])
		"windmill": _lm_windmill(center, yaw)
		"rock_garden": _lm_rock_garden(center, yaw, rng)
		"pagoda": _lm_pagoda(center, yaw)

## 地标局部坐标 → 世界变换（先按朝向转，再平移）
func _lm_xf(center: Vector3, yaw: float, local: Vector3) -> Transform3D:
	var b := Basis(Vector3.UP, yaw)
	return Transform3D(b, center + b * local)

## 取（并缓存）指定形状的网格
func _lm_mesh(key: String, kind: String, a: float, b: float, c: float, radial: int) -> Mesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m: Mesh
	match kind:
		"box":
			var mb := BoxMesh.new()
			mb.size = Vector3(a, b, c)
			m = mb
		"cyl":
			var mc := CylinderMesh.new()
			mc.top_radius = a
			mc.bottom_radius = b
			mc.height = c
			mc.radial_segments = radial
			m = mc
		"sphere":
			var ms := SphereMesh.new()
			ms.radius = a
			ms.height = b
			m = ms
		_:
			m = BoxMesh.new()
	_mesh_cache[key] = m
	return m

## 把一个部件实例攒进对应分桶（同名部件共用一套网格与材质）
func _lm_push(key: String, mesh: Mesh, color: Color, xf: Transform3D) -> void:
	if not _landmark_parts.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_landmark_parts[key] = {"mesh": mesh, "mat": mat, "xforms": []}
	_landmark_parts[key]["xforms"].append(xf)

func _lm_box(key: String, size: Vector3, color: Color, xf: Transform3D) -> void:
	_lm_push(key, _lm_mesh(key, "box", size.x, size.y, size.z, 0), color, xf)

func _lm_cyl(key: String, top: float, bottom: float, h: float, radial: int,
		color: Color, xf: Transform3D) -> void:
	_lm_push(key, _lm_mesh(key, "cyl", top, bottom, h, radial), color, xf)

func _lm_sphere(key: String, radius: float, height: float, color: Color, xf: Transform3D) -> void:
	_lm_push(key, _lm_mesh(key, "sphere", radius, height, 0.0, 0), color, xf)

## 花田：先铺一大块色块做底色，再点缀单朵小花
func _lm_flower_field(center: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var colors := [Color(0.95, 0.85, 0.20), Color(0.92, 0.35, 0.35),
		Color(0.88, 0.88, 0.94), Color(0.66, 0.42, 0.78)]
	# 大面积色块做花田底色：远处就能看见成片彩色花海，而不是零星像素点
	var patch_i := rng.randi() % colors.size()
	_lm_box("lm_patch_%d" % patch_i, Vector3(32.0, 0.10, 24.0), colors[patch_i],
		_lm_xf(center, yaw, Vector3(0.0, 0.08, 0.0)))
	for gx in range(-4, 5):
		for gz in range(-3, 4):
			var local := Vector3(gx * 3.4 + rng.randf_range(-0.6, 0.6), 0.36,
				gz * 3.2 + rng.randf_range(-0.6, 0.6))
			var ci := rng.randi() % colors.size()
			_lm_sphere("lm_flower_%d" % ci, 0.30, 0.50, colors[ci],
				_lm_xf(center, yaw, local))

## 村庄：三间带瓦顶的农舍 + 篱笆
func _lm_village(center: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	for h in range(3):
		var local := Vector3((h - 1) * 14.0 + rng.randf_range(-2.0, 2.0), 0.0,
			rng.randf_range(-8.0, 8.0))
		_lm_box("lm_house_wall", Vector3(6.0, 4.0, 5.0), Color(0.92, 0.89, 0.80),
			_lm_xf(center, yaw, local + Vector3(0.0, 2.0, 0.0)))
		var roof_xf := _lm_xf(center, yaw, local + Vector3(0.0, 5.2, 0.0))
		roof_xf = roof_xf * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO)
		_lm_cyl("lm_house_roof", 0.0, 4.6, 2.6, 4, Color(0.60, 0.22, 0.18), roof_xf)
		_lm_box("lm_house_door", Vector3(1.2, 2.2, 0.12), Color(0.35, 0.24, 0.16),
			_lm_xf(center, yaw, local + Vector3(0.0, 1.1, -2.56)))
	for f in range(-2, 3):
		_lm_box("lm_fence", Vector3(2.4, 0.9, 0.15), Color(0.62, 0.50, 0.34),
			_lm_xf(center, yaw, Vector3(f * 5.0, 0.45, 14.0)))

## 湖泊：一片水面 + 岸边一圈芦苇
func _lm_lake(center: Vector3, yaw: float) -> void:
	_lm_cyl("lm_lake_water", LAKE_WATER_RADIUS, LAKE_WATER_RADIUS, 0.4, 28,
		Color(0.20, 0.46, 0.62),
		_lm_xf(center, yaw, Vector3(0.0, 0.28, 0.0)))
	for k in range(24):
		var a := TAU * float(k) / 24.0
		_lm_cyl("lm_reed", 0.04, 0.08, 1.8, 4, Color(0.55, 0.60, 0.28),
			_lm_xf(center, yaw, Vector3(cos(a) * LAKE_REED_RADIUS, 0.9,
				sin(a) * LAKE_REED_RADIUS)))

## 雪山：三座锥形山峰 + 雪顶。
## ## 为什么只向远离道路的一侧展开
## 旧版三座山沿横向 ±70m 排开、坡脚半径 36–64m，山脚会直接盖住整条路面；
## 车辆又被限制在路面内，看起来就是"撞穿白色雪山"。
## 现在三座山沿**路的方向**错开，横向只向路外侧错开：
## 最近一座的坡脚内缘也至少离路缘 6m，车辆永远碰不到山体。
## 横向/纵向偏移直接用世界方向（路法线 / 切线）算，不走 _lm_xf 的局部轴：
## Basis 绕 Y 的旋转轴与道路法线并不重合，按局部 X 外推会斜着压到路面。
func _lm_snow_peak(center: Vector3, tangent: Vector3, side: float,
		rng: RandomNumberGenerator) -> void:
	var outward := Vector3(-tangent.z, 0.0, tangent.x) * side
	for k in range(3):
		# 高度按 5m 取整：网格缓存按 key 复用，同一 key 必须真的是同一尺寸，
		# 否则坡脚半径与按键算出的避让距离对不上（旧代码三种山其实共用第一个尺寸）
		var h := 45.0 + 5.0 * float(rng.randi_range(0, 6))
		var r := h * 0.62
		var key := "lm_snow_%d" % int(h)
		var along := (float(k) - 1.0) * (r * 1.4 + 20.0) + rng.randf_range(-8.0, 8.0)
		# 坡脚内缘 = 地标中心 + 6 + k×10（米），地标中心本身离路缘 ≥ lat_min(18m)
		var out := r + 6.0 + float(k) * 10.0
		var pos := center + outward * out + tangent * along
		var b := Basis(Vector3.UP, atan2(tangent.x, -tangent.z))
		_lm_cyl(key, 0.0, r, h, 8, Color(0.88, 0.92, 0.96),
			Transform3D(b, pos + Vector3(0.0, h * 0.5, 0.0)))
		_lm_cyl("lm_snowcap_%d" % int(h), 0.0, r * 0.35, h * 0.28, 8,
			Color(0.98, 0.99, 1.0), Transform3D(b, pos + Vector3(0.0, h * 0.86, 0.0)))

## 秋林：树干 + 暖色树冠
func _lm_grove(center: Vector3, yaw: float, rng: RandomNumberGenerator, colors: Array) -> void:
	for k in range(9):
		var local := Vector3(rng.randf_range(-18.0, 18.0), 0.0, rng.randf_range(-18.0, 18.0))
		_lm_cyl("lm_grove_trunk", 0.18, 0.26, 2.4, 6, Color(0.36, 0.26, 0.18),
			_lm_xf(center, yaw, local + Vector3(0.0, 1.2, 0.0)))
		var ci := k % colors.size()
		_lm_sphere("lm_grove_%d" % ci, 2.4, 3.6, colors[ci],
			_lm_xf(center, yaw, local + Vector3(0.0, 3.6, 0.0)))

## 风车：塔身 + 机舱 + 三片叶轮
func _lm_windmill(center: Vector3, yaw: float) -> void:
	_lm_cyl("lm_tower", 1.2, 2.4, 16.0, 10, Color(0.88, 0.88, 0.84),
		_lm_xf(center, yaw, Vector3(0.0, 8.0, 0.0)))
	_lm_box("lm_nacelle", Vector3(1.6, 1.6, 3.0), Color(0.80, 0.80, 0.78),
		_lm_xf(center, yaw, Vector3(0.0, 16.4, 0.6)))
	for k in range(3):
		var blade := _lm_xf(center, yaw, Vector3(0.0, 16.4, -1.6))
		blade = blade * Transform3D(Basis(Vector3.FORWARD, TAU * float(k) / 3.0),
			Vector3(0.0, 3.6, 0.0))
		_lm_box("lm_blade", Vector3(0.35, 7.2, 0.18), Color(0.94, 0.94, 0.92), blade)

## 石庭：几块高低不一的卵石
func _lm_rock_garden(center: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	for k in range(6):
		var local := Vector3(rng.randf_range(-16.0, 16.0), 0.0, rng.randf_range(-16.0, 16.0))
		var s := rng.randf_range(2.0, 4.5)
		var xf := _lm_xf(center, yaw, local + Vector3(0.0, s * 0.4, 0.0))
		xf = xf * Transform3D(Basis.IDENTITY.scaled(Vector3(s, s * 0.8, s)), Vector3.ZERO)
		_lm_sphere("lm_rock", 1.0, 2.0, Color(0.48, 0.45, 0.42), xf)

## 宝塔：基座 + 四柱 + 两层飞檐 + 塔刹
func _lm_pagoda(center: Vector3, yaw: float) -> void:
	_lm_box("lm_pagoda_base", Vector3(12.0, 0.6, 12.0), Color(0.72, 0.68, 0.60),
		_lm_xf(center, yaw, Vector3(0.0, 0.3, 0.0)))
	for x in [-4.0, 4.0]:
		for z in [-4.0, 4.0]:
			_lm_cyl("lm_pagoda_pillar", 0.35, 0.35, 6.0, 8, Color(0.66, 0.18, 0.15),
				_lm_xf(center, yaw, Vector3(x, 3.6, z)))
	for tier in range(2):
		var roof_xf := _lm_xf(center, yaw, Vector3(0.0, 7.6 + tier * 2.6, 0.0))
		roof_xf = roof_xf * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO)
		_lm_cyl("lm_pagoda_roof%d" % tier, 0.0, 8.5 - tier * 3.0, 3.0, 4,
			Color(0.20, 0.42, 0.26), roof_xf)
	_lm_sphere("lm_pagoda_finial", 0.7, 1.4, Color(0.85, 0.68, 0.24),
		_lm_xf(center, yaw, Vector3(0.0, 11.8, 0.0)))

## 把攒好的部件按类型提交为 MultiMesh
func _flush_landmark_parts() -> void:
	for key in _landmark_parts:
		var part: Dictionary = _landmark_parts[key]
		var xforms: Array[Transform3D] = []
		for xf in part["xforms"]:
			xforms.append(xf)
		_add_multimesh("Landmark_%s" % str(key), part["mesh"], part["mat"], xforms)
