class_name RoadViewpoints
extends RoadPart
## 观景点：每条风景带在路侧放一处可停车的观景台。
##
## ## 为什么是 RoadPart 组件
## 观景点和地标、路牌一样是"往路上放东西"：按里程选点、路侧放几何。
## 选址必须避开桥位 / 隧道（埋深过大）/ 水面，标记几何只挂在自己身上。
##
## ## 逻辑与表现分离
## 这里只负责**选址 + 标记模型**；进入半径、停车判定、按 E 拍照与收集
## 全部在 ViewpointTracker（纯逻辑）里，二者通过 RoadSystem.get_viewpoints()
## 交接一份纯数据列表。

## 观景点数据：{index, id, label, weather, weather_sub, mileage,
##              center, radius, side, tangent}
var _viewpoints: Array = []

## 每条风景带最多尝试几个候选里程（避开桥/隧道/水面后仍失败就跳过该段）
const ATTEMPTS := 4

func build(ctx: RoadContext) -> void:
	_viewpoints.clear()
	var cfg: Dictionary = ConfigManager.get_section("viewpoints", {})
	if not bool(cfg.get("enabled", true)):
		return
	var terrain = ctx.terrain
	if terrain == null or not ctx.route_ready():
		return
	var pts := ctx.points()
	var n := pts.size()
	if n < 3:
		return
	var total := ctx.total_length()
	var half := ctx.road_width() * 0.5
	var lateral := float(cfg.get("lateral_offset", 14.0))
	var radius := float(cfg.get("zone_radius", 20.0))
	var frac := clampf(float(cfg.get("mileage_fraction", 0.62)), 0.1, 0.9)
	# 独立随机流（3 号）：不挪动植被(0/1)、地标(2)、路牌(31) 的既有序列
	var rng := RoadRandom.make_rng(3)

	var driveways: Array[Transform3D] = []
	var platforms: Array[Transform3D] = []
	var benches: Array[Transform3D] = []
	var poles: Array[Transform3D] = []
	var signs: Array[Transform3D] = []
	var beacons: Array[Transform3D] = []

	var segs: Array = ctx.route.get_segments()
	for i in range(segs.size()):
		var seg: Dictionary = segs[i]
		var side := 1.0 if i % 2 == 0 else -1.0
		var zone: Dictionary = _pick_zone(ctx, seg, i, side, frac, lateral, radius, rng, total)
		if zone.is_empty():
			continue
		_viewpoints.append(zone)
		_marker_xforms(ctx, zone, driveways, platforms, benches, poles, signs, beacons)

	if not platforms.is_empty():
		var spec: Dictionary = RoadConstants.VIEWPOINT_SPEC
		var platform: Array = spec["platform"]
		var dw_width := float(spec["driveway_width"])
		var dw_thick := float(spec["driveway_thickness"])
		_add_multimesh("ViewpointDriveway",
			_box_mesh(Vector3(1.0, dw_thick, dw_width)),
			_part_material(RoadConstants.ROAD_ASPHALT), driveways)
		_add_multimesh("ViewpointPlatform", _cyl_mesh(
				float(platform[0]), float(platform[1]), int(platform[2])),
			_part_material(Color(0.56, 0.55, 0.50)), platforms)
		_add_multimesh("ViewpointBench", _box_mesh(_v3(spec["bench"])),
			_part_material(Color(0.55, 0.38, 0.22)), benches)
		_add_multimesh("ViewpointPole", _box_mesh(_v3(spec["pole"])),
			_part_material(Color(0.78, 0.78, 0.74)), poles)
		_add_multimesh("ViewpointSign", _box_mesh(_v3(spec["sign"])),
			_part_material(Color(0.20, 0.45, 0.38)), signs)
		_add_multimesh("ViewpointBeacon", _sphere_mesh(float(spec["beacon"])),
			_part_material(Color(1.0, 0.86, 0.32), 2.0), beacons)
	DebugLogger.log_msg("观景点生成完成：%d 处" % _viewpoints.size())

## 选一处满足约束的观景点；失败返回空字典
func _pick_zone(ctx: RoadContext, seg: Dictionary, i: int, side: float,
		frac: float, lateral: float, radius: float,
		rng: RandomNumberGenerator, total: float) -> Dictionary:
	var terrain = ctx.terrain
	var n := ctx.points().size()
	var half := ctx.road_width() * 0.5
	for _attempt in range(ATTEMPTS):
		var f := clampf(frac + rng.randf_range(-0.10, 0.10), 0.15, 0.85)
		var s := float(seg["start"]) + float(seg["length"]) * f
		var idx := int(fposmod(s, total) / total * float(n)) % n
		var fr := ctx.frame_at(idx)
		var p: Vector3 = fr["point"]
		var normal: Vector3 = fr["normal"]
		var center: Vector3 = p + normal * (side * (half + lateral))
		# 露天、干燥、非桥位：桥下/隧道内/水面都不能设观景台
		if bool(terrain.is_bridge_at(p.x, p.z)):
			continue
		if float(terrain.sample_wild_height(p)) - p.y > 6.0:
			continue
		if bool(terrain.is_water(center.x, center.z)):
			continue
		center.y = float(terrain.sample_height(center)) + 0.02
		return {
			"index": i,
			"id": "%s:%d" % [str(seg.get("type", "")), i],
			"label": str(seg.get("label", "")),
			"weather": str(seg.get("weather", "")),
			"weather_sub": str(seg.get("weather_sub", "")),
			"mileage": s,
			"center": center,
			"radius": radius,
			"side": side,
			"tangent": fr["tangent"],
		}
	return {}

## 标记部件的世界变换（引道 / 平台 / 长椅 / 立杆 / 标牌 / 信标）
func _marker_xforms(ctx: RoadContext, zone: Dictionary,
		driveways: Array[Transform3D], platforms: Array[Transform3D],
		benches: Array[Transform3D], poles: Array[Transform3D],
		signs: Array[Transform3D], beacons: Array[Transform3D]) -> void:
	var spec: Dictionary = RoadConstants.VIEWPOINT_SPEC
	var center: Vector3 = zone["center"]
	var tangent: Vector3 = zone["tangent"]
	var b := Basis(Vector3.UP, atan2(tangent.x, -tangent.z))
	driveways.append(_access_driveway_xform(ctx, center,
		float(spec["driveway_width"]), float(spec["driveway_thickness"]),
		float(spec["driveway_top"])))
	platforms.append(Transform3D(b, center + Vector3(0.0, float(spec["platform_y"]), 0.0)))
	benches.append(Transform3D(b, center + b * _v3(spec["bench_offset"])))
	poles.append(Transform3D(b, center + b * _v3(spec["pole_offset"])))
	signs.append(Transform3D(b, center + b * _v3(spec["sign_offset"])))
	beacons.append(Transform3D(b, center + b * _v3(spec["beacon_offset"])))

## 观景点纯数据列表（ViewpointTracker 消费）
func get_viewpoints() -> Array:
	return _viewpoints

func _part_material(color: Color, emission := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat

## 规格数组 [x, y, z] → Vector3
func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func _box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

func _cyl_mesh(radius: float, height: float, radial: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = radial
	return m

func _sphere_mesh(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	return m
