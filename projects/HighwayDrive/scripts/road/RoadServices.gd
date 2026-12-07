class_name RoadServices
extends RoadPart
## 服务区：每条风景带在路侧放一处可停车的加油点。
##
## ## 职责边界
## 与观景点同构：按里程选点、路侧放几何、输出纯数据列表。
## 选中与判停/加油逻辑在 FuelSystem（纯逻辑）里，本组件不参与。
## 选址避开桥位 / 隧道（埋深过大）/ 水面；与观景点错开里程并分置两侧。

var _services: Array = []

const ATTEMPTS := 4

func build(ctx: RoadContext) -> void:
	_services.clear()
	var cfg: Dictionary = ConfigManager.get_section("fuel", {})
	if not bool(cfg.get("enabled", true)):
		return
	var terrain = ctx.terrain
	if terrain == null or not ctx.route_ready():
		return
	var n := ctx.points().size()
	if n < 3:
		return
	var total := ctx.total_length()
	var lateral := float(cfg.get("service_lateral_offset", 11.0))
	var radius := float(cfg.get("service_zone_radius", 22.0))
	var frac := clampf(float(cfg.get("service_fraction", 0.22)), 0.1, 0.9)
	# 每条风景带的服务区数量（0=关闭，1=默认，2=加密）；改动后需重新生成本关
	var per_seg := clampi(int(cfg.get("service_per_segment", 1)), 0, 2)
	# 独立随机流（4 号）：与观景点(3)/植被(0,1)/地标(2)/路牌(31) 互不干扰
	var rng := RoadRandom.make_rng(4)

	var driveways: Array[Transform3D] = []
	var pads: Array[Transform3D] = []
	var roofs: Array[Transform3D] = []
	var pillars: Array[Transform3D] = []
	var pumps: Array[Transform3D] = []
	var signs: Array[Transform3D] = []
	var boards: Array[Transform3D] = []

	var segs: Array = ctx.route.get_segments()
	for i in range(segs.size()):
		var seg: Dictionary = segs[i]
		# 与观景点（偶数段右侧）相反：服务区放左侧
		var side := -1.0 if i % 2 == 0 else 1.0
		for slot in range(per_seg):
			# 同段两处时按 0.5 段长错开，避免背靠背
			var f_base := frac if per_seg <= 1 else clampf(frac + 0.5 * float(slot), 0.1, 0.9)
			var zone: Dictionary = _pick_zone(ctx, seg, i, slot, side, f_base,
				lateral, radius, rng, total)
			if zone.is_empty():
				continue
			_services.append(zone)
			_marker_xforms(ctx, zone, driveways, pads, roofs, pillars, pumps, signs, boards)

	if not pads.is_empty():
		var spec: Dictionary = RoadConstants.SERVICE_SPEC
		var pad: Array = spec["pad"]
		var dw_width := float(spec["driveway_width"])
		var dw_thick := float(spec["driveway_thickness"])
		_add_multimesh("ServiceDriveway",
			_box_mesh(Vector3(1.0, dw_thick, dw_width)),
			_part_material(RoadConstants.ROAD_ASPHALT), driveways)
		_add_multimesh("ServicePad", _cyl_mesh(
				float(pad[0]), float(pad[1]), int(pad[2])),
			_part_material(Color(0.44, 0.45, 0.46)), pads)
		_add_multimesh("ServiceRoof", _box_mesh(_v3(spec["roof"])),
			_part_material(Color(0.90, 0.90, 0.88)), roofs)
		_add_multimesh("ServicePillar", _box_mesh(_v3(spec["pillar"])),
			_part_material(Color(0.86, 0.86, 0.84)), pillars)
		_add_multimesh("ServicePump", _box_mesh(_v3(spec["pump"])),
			_part_material(Color(0.80, 0.26, 0.20)), pumps)
		_add_multimesh("ServiceSignPole", _box_mesh(_v3(spec["sign_pole"])),
			_part_material(Color(0.78, 0.78, 0.74)), signs)
		_add_multimesh("ServiceSignBoard", _box_mesh(_v3(spec["sign_board"])),
			_part_material(Color(0.16, 0.35, 0.62)), boards)
	DebugLogger.log_msg("服务区生成完成：%d 处" % _services.size())

func _pick_zone(ctx: RoadContext, seg: Dictionary, i: int, slot: int, side: float,
		frac: float, lateral: float, radius: float,
		rng: RandomNumberGenerator, total: float) -> Dictionary:
	var terrain = ctx.terrain
	var n := ctx.points().size()
	var half := ctx.road_width() * 0.5
	for _attempt in range(ATTEMPTS):
		var f := clampf(frac + rng.randf_range(-0.08, 0.08), 0.1, 0.9)
		var s := float(seg["start"]) + float(seg["length"]) * f
		var idx := int(fposmod(s, total) / total * float(n)) % n
		var fr := ctx.frame_at(idx)
		var p: Vector3 = fr["point"]
		var normal: Vector3 = fr["normal"]
		var center: Vector3 = p + normal * (side * (half + lateral))
		if bool(terrain.is_bridge_at(p.x, p.z)):
			continue
		if float(terrain.sample_wild_height(p)) - p.y > 6.0:
			continue
		if bool(terrain.is_water(center.x, center.z)):
			continue
		center.y = float(terrain.sample_height(center)) + 0.02
		return {
			"index": i,
			"id": "service:%d:%d" % [i, slot],
			"label": str(seg.get("label", "")),
			"mileage": s,
			"center": center,
			"radius": radius,
			"side": side,
			"tangent": fr["tangent"],
		}
	return {}

## 服务区部件变换（引道 / 停车坪 / 雨棚 / 立柱 / 油泵 / 立杆 / 标牌）
func _marker_xforms(ctx: RoadContext, zone: Dictionary,
		driveways: Array[Transform3D], pads: Array[Transform3D],
		roofs: Array[Transform3D], pillars: Array[Transform3D],
		pumps: Array[Transform3D], signs: Array[Transform3D],
		boards: Array[Transform3D]) -> void:
	var spec: Dictionary = RoadConstants.SERVICE_SPEC
	var center: Vector3 = zone["center"]
	var tangent: Vector3 = zone["tangent"]
	var b := Basis(Vector3.UP, atan2(tangent.x, -tangent.z))
	driveways.append(_access_driveway_xform(ctx, center,
		float(spec["driveway_width"]), float(spec["driveway_thickness"]),
		float(spec["driveway_top"])))
	pads.append(Transform3D(b, center + Vector3(0.0, float(spec["pad_y"]), 0.0)))
	roofs.append(Transform3D(b, center + Vector3(0.0, float(spec["roof_y"]), 0.0)))
	var xs: Array = spec["pillar_xs"]
	var zs: Array = spec["pillar_zs"]
	for px in xs:
		for pz in zs:
			pillars.append(Transform3D(b, center + b * Vector3(
				float(px), float(spec["pillar_y"]), float(pz))))
	pumps.append(Transform3D(b, center + b * _v3(spec["pump_offset"])))
	signs.append(Transform3D(b, center + b * _v3(spec["sign_offset"])))
	boards.append(Transform3D(b, center + b * _v3(spec["board_offset"])))

## 服务区纯数据列表（FuelSystem 消费）
func get_services() -> Array:
	return _services

## 规格数组 [x, y, z] → Vector3
func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func _part_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat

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
