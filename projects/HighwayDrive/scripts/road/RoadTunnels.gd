class_name RoadTunnels
extends RoadPart
## 山体隧道：在路面被地形深埋的路段生成隧道管壁、洞口与山体外壳。
##
## ## 为什么是"山体外壳 + 管壁"，而不是直接改地形
## 地形是一张单面高度场网格，本身没有真正的"洞"：
##   · 若把隧道段地形恢复成山高，路面上方会横着一面山体表面，把洞口整个挡住；
##   · 若把网格挖掉一片，又会露出地形网格的底面与切边。
## 因此保留现有走廊压平（路堑），在它上面罩一个山体外壳，再加混凝土管壁：
## 从外面看是山脚开了一个洞口，从里面看是完整隧道，路堑被外壳完全遮住。
##
## ## 为什么只选少量最深路段
## 本项目的路面高程是低频大起伏波，路面低于周边平地的时间很长
## （埋深超阈值的连续路段可达数公里）。全段开隧道会让玩家长时间看不到
## 沿途风景，所以只在最深的 `count` 处各开一段定长隧道：
## 两端仍是路堑，形成"路堑 → 洞口 → 隧道 → 洞口 → 路堑"的形态。
##
## ## 位置是确定性的
## 完全由地形高度与路面高程算出，不使用随机数；换地形种子或纵断面后，
## 隧道会跟着挪到新的最深路段。

const TUBE_SEGS := 12   # 管壁拱形截面分段
const MOUND_SEGS := 12  # 山体外壳截面分段（与拱形同参数配对，用于洞口端面）

## 每个洞口的中心点与"进洞方向"（供外部调试 / 验收截图定位）
var portal_points: Array[Vector3] = []
var portal_forwards: Array[Vector3] = []

## 顶点 / 索引收集器：同类材质合并成一次 draw call
class _Geo:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()

	## a、b 是环 A 上相邻两点，c、d 是环 B 上对应的相邻两点
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var base := vertices.size()
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		vertices.append(d)
		indices.append(base); indices.append(base + 1); indices.append(base + 2)
		indices.append(base + 2); indices.append(base + 1); indices.append(base + 3)

func build(ctx: RoadContext) -> void:
	var terrain = ctx.terrain
	var pts := ctx.points()
	var n := pts.size()
	if terrain == null or n < 3:
		return
	var cfg := _read_cfg()
	var bury := _bury_depths(terrain, pts)
	var spans := _select_spans(bury, ctx, cfg)
	if spans.is_empty():
		DebugLogger.log_msg("隧道：未找到满足埋深条件的路段，跳过")
		return

	var mound := _Geo.new()
	var tube := _Geo.new()
	var portal := _Geo.new()
	var lamp_xforms: Array[Transform3D] = []
	var total_len := 0.0
	for span: Dictionary in spans:
		total_len += _build_span(ctx, bury, span, cfg, mound, tube, portal, lamp_xforms)

	# 山体外壳与地表同色：取隧道所在风景段的草地色，避免混搭画风
	_add_part_mesh("TunnelMound", mound, _lit_material(_ground_color(ctx, spans[0])))
	_add_part_mesh("TunnelTube", tube, _tube_material())
	_add_part_mesh("TunnelPortal", portal, _lit_material(Color(0.66, 0.65, 0.62)))
	if not lamp_xforms.is_empty():
		var lamp := BoxMesh.new()
		lamp.size = Vector3(1.4, 0.16, 0.30)
		_add_multimesh("TunnelLamps", lamp, _lamp_material(), lamp_xforms)
	DebugLogger.log_msg("隧道生成完成：%d 处，总长 %.0fm" % [spans.size(), total_len])

# ---------------------------------------------------------------- 选址

## 每个路点的埋深：原始地形高度 - 路面高度。桥位是"路架在山谷上"，
## 与隧道（山体压在路面上）互斥，直接排除。
func _bury_depths(terrain, pts: PackedVector3Array) -> PackedFloat32Array:
	var bury := PackedFloat32Array()
	bury.resize(pts.size())
	for i in range(pts.size()):
		var p := pts[i]
		if terrain.is_bridge_at(p.x, p.z):
			bury[i] = -1000.0
			continue
		bury[i] = float(terrain.sample_wild_height(p)) - p.y
	return bury

## 选出 count 处最深的可建隧道路段：以最深点为中心取 target_length 长的窗口，
## 两端收缩到埋深仍 ≥ min_bury 的位置；各处之间至少隔 separation 米。
func _select_spans(bury: PackedFloat32Array, ctx: RoadContext, cfg: Dictionary) -> Array:
	var n := bury.size()
	var avg_step := ctx.total_length() / float(n)
	var half := maxi(1, int(round(float(cfg["target_length"]) * 0.5 / avg_step)))
	var separation := maxi(half, int(round(float(cfg["separation"]) / avg_step)))
	var used := PackedByteArray()
	used.resize(n)
	used.fill(0)
	var spans: Array = []
	for _k in range(int(cfg["count"])):
		var best := -1
		var best_bury := float(cfg["placement_threshold"])
		for i in range(n):
			if used[i] == 0 and bury[i] > best_bury:
				best_bury = bury[i]
				best = i
		if best < 0:
			break
		var a := best - half
		var b := best + half
		while a < best and _bury_at(bury, a) < float(cfg["min_bury"]):
			a += 1
		while b > best and _bury_at(bury, b) < float(cfg["min_bury"]):
			b -= 1
		# 该处附近不再选第二处，保证隧道之间留出足够的露天路段
		for k in range(-separation, separation + 1):
			used[((best + k) % n + n) % n] = 1
		# 起点（里程 0）不放在隧道里：玩家出生就要能看见沿途风景
		if a < 0 or b >= n:
			continue
		if float(b - a + 1) * avg_step < float(cfg["min_length"]):
			continue
		spans.append({"start": a, "count": b - a + 1})
	return spans

func _bury_at(bury: PackedFloat32Array, idx: int) -> float:
	var n := bury.size()
	return bury[((idx % n) + n) % n]

# ---------------------------------------------------------------- 几何

## 一段隧道：外壳 + 管壁 + 两端洞口，返回该段长度（米）
func _build_span(ctx: RoadContext, bury: PackedFloat32Array, span: Dictionary,
		cfg: Dictionary, mound: _Geo, tube: _Geo, portal: _Geo,
		lamp_xforms: Array[Transform3D]) -> float:
	var n := ctx.points().size()
	var start := int(span["start"])
	var count := int(span["count"])
	var tube_half: float = ctx.road_width() * 0.5 + float(cfg["wall_margin"])
	var arch_h := float(cfg["arch_height"])
	var mound_half := maxf(float(cfg["mound_half_width"]), tube_half + 6.0)
	var lift := float(cfg["mound_lift"])
	var avg_step := ctx.total_length() / float(n)
	var lamp_step := maxi(1, int(round(float(cfg["light_spacing"]) / avg_step)))

	# 每段横截面的路面坐标系与山体高度：外壳 / 管壁 / 端面共用同一批
	var frames: Array = []
	var crests := PackedFloat32Array()
	for k in range(count + 1):
		var idx := (start + k) % n
		frames.append(ctx.frame_at(idx))
		crests.append(maxf(_bury_at(bury, idx) + lift, 3.0))

	for k in range(count):
		var f0: Dictionary = frames[k]
		var f1: Dictionary = frames[k + 1]
		_band(mound, _mound_ring(f0, crests[k], mound_half),
			_mound_ring(f1, crests[k + 1], mound_half))
		_band(tube, _arch_ring(f0, tube_half, arch_h),
			_arch_ring(f1, tube_half, arch_h))
		# 拱顶灯：按配置间距沿路布置
		if k % lamp_step == 0:
			var p: Vector3 = f0["point"]
			var tangent: Vector3 = f0["tangent"]
			var yaw := atan2(tangent.x, -tangent.z)
			lamp_xforms.append(Transform3D(
				Basis(Vector3.UP, -yaw), p + Vector3(0.0, arch_h - 0.5, 0.0)))

	# 两端：山体端面填满拱洞以外的区域，再用混凝土圈装饰洞口
	for end_k: int in [0, count]:
		var f: Dictionary = frames[end_k]
		var inward: Vector3 = f["tangent"] if end_k == 0 else -Vector3(f["tangent"])
		var outward := -inward
		var center: Vector3 = f["point"] + Vector3(0.0, 1.8, 0.0)
		portal_points.append(center)
		portal_forwards.append(inward)
		_band(mound, _mound_ring(f, crests[end_k], mound_half),
			_arch_ring(f, tube_half, arch_h))
		_build_portal_ring(f, outward, tube_half, arch_h, cfg, portal)

	return float(count) * avg_step

## 山体外壳截面：横向余弦丘形，中心最高（crest），两侧落到路面高度
func _mound_ring(f: Dictionary, crest: float, half: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	var p: Vector3 = f["point"]
	var normal: Vector3 = f["normal"]
	for j in range(MOUND_SEGS + 1):
		var u := float(j) / float(MOUND_SEGS)
		var off := (2.0 * u - 1.0) * half
		var prof := 0.5 * (1.0 + cos(PI * absf(off) / half))
		ring.append(p + normal * off + Vector3(0.0, crest * prof, 0.0))
	return ring

## 拱洞截面：从左侧地面到右侧地面的半椭圆（u=0 左、u=1 右，与山体截面同向配对）
func _arch_ring(f: Dictionary, half: float, height: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	var p: Vector3 = f["point"]
	var normal: Vector3 = f["normal"]
	for j in range(TUBE_SEGS + 1):
		var theta := PI * (1.0 - float(j) / float(TUBE_SEGS))
		ring.append(p + normal * (half * cos(theta)) + Vector3(0.0, height * sin(theta), 0.0))
	return ring

## 混凝土洞口圈：拱洞放大一圈并沿朝外方向伸出 portal_depth，形成有厚度的门框
func _build_portal_ring(f: Dictionary, outward: Vector3, half: float, height: float,
		cfg: Dictionary, geo: _Geo) -> void:
	var scale := float(cfg["portal_scale"])
	var depth := float(cfg["portal_depth"])
	var inner0 := _arch_ring(f, half, height)
	var outer0 := _arch_ring(f, half * scale, height * scale)
	var inner1 := _offset_ring(inner0, outward * depth)
	var outer1 := _offset_ring(outer0, outward * depth)
	_band(geo, outer1, inner1)  # 正对来车的外端环面
	_band(geo, inner0, inner1)  # 洞口内壁短筒
	_band(geo, outer0, outer1)  # 外圈侧壁

func _offset_ring(ring: PackedVector3Array, offset: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(ring.size())
	for i in range(ring.size()):
		out[i] = ring[i] + offset
	return out

## 在两条等长环之间铺三角带（环之间不需要首尾闭合）
func _band(geo: _Geo, ring_a: PackedVector3Array, ring_b: PackedVector3Array) -> void:
	var segs := mini(ring_a.size(), ring_b.size()) - 1
	for j in range(segs):
		geo.quad(ring_a[j], ring_a[j + 1], ring_b[j], ring_b[j + 1])

# ---------------------------------------------------------------- 配置与材质

func _read_cfg() -> Dictionary:
	var defaults := {
		"count": 2, "placement_threshold": 9.0, "target_length": 220.0,
		"min_length": 60.0, "min_bury": 5.0, "separation": 700.0,
		"mound_half_width": 46.0, "mound_lift": 1.5, "wall_margin": 0.9,
		"arch_height": 5.5, "portal_scale": 1.22, "portal_depth": 1.4,
		"light_spacing": 25.0,
	}
	var cfg := {}
	for key: String in defaults:
		cfg[key] = ConfigManager.get_value("tunnel", key, defaults[key])
	return cfg

## 山体外壳颜色：优先取隧道起点所属风景段的草地色
func _ground_color(ctx: RoadContext, span: Dictionary) -> Color:
	if ctx.route_ready():
		var d := ctx.distance_at_index(int(span["start"]), ctx.points().size())
		var pal: Array = ctx.route.sample(d).get("ground", [])
		if not pal.is_empty():
			var c: Array = pal[pal.size() / 2]
			return Color(float(c[0]), float(c[1]), float(c[2]))
	return Color(0.34, 0.43, 0.28)

func _lit_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

## 管壁用无光照深灰：太阳没有开阴影，若按受光材质渲染，
## 山体内部会被阳光照亮，失去"进了隧道"的感觉
func _tube_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.21, 0.22)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _lamp_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.90, 0.60)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.86, 0.5)
	mat.emission_energy_multiplier = 3.0
	return mat

func _add_part_mesh(node_name: String, geo: _Geo, mat: StandardMaterial3D) -> void:
	if geo.vertices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = geo.vertices
	arrays[Mesh.ARRAY_INDEX] = geo.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	add_child(inst)
