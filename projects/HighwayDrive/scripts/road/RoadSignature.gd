class_name RoadSignature
extends RefCounted
## 道路结构指纹（**纯 CPU 计算，不依赖渲染**）。
##
## ## 为什么需要它
## 道路重构要证明"行为完全不变"，光比截图不够——渲染层本身就有亚像素噪声，
## 同一份代码连跑两次截图也会有零点几个灰阶的差（车辆物理落位 → 俯仰角
## 差 4e-7 弧度 → MSAA 把这 0.4 微米的位移放大成边缘抖动）。
## 指纹把道路的关键结构量压成一行可比较的字符串：
##   · 中心线采样点数 / 路宽 / 闭环总长 / 起点 / 起始朝向
##   · 沿路风景带分段数与逐段参数
##   · 每一类生成物（乔木 / 草花 / 地标 / 桥梁 / 路牌）的实例数、
##     **实例变换哈希**、网格顶点数与颜色
##   · 路牌文字（内容与顺序）
## 拆分前后逐项对比这一行字符串，即可判定行为是否漂移。
##
## ## 为什么放在独立文件
## 指纹需要同时适配"拆分前（单文件 RoadSystem）"与"拆分后（组件化）"两种内部布局，
## 成员名与节点层级完全不同。放在这里，两种布局都调用同一份实现，
## 比较才有意义——否则两份各自实现很容易在细节上分叉，比对就失去意义。
##
## ## 兼容两种布局的做法
## 1) 成员用 `get_property_list()` 探测：拿到就用，没拿到就退到默认值；
## 2) 几何部分统一按"递归遍历 RoadSystem 子树、跳过 TerrainSystem"收集，
##    因此**不关心网格节点挂在哪一层组件下**——拆分前挂在 RoadSystem 直接子节点、
##    拆分后挂在各组件节点下，收集到的集合完全一致；
## 3) 所有分组先按名字排序再拼串，保证遍历顺序不影响结果。

## 地形子树在 RoadSystem 下挂着自己的节点，采集道路指纹时必须跳过：
## 地形是另一层模块（scripts/terrain/），它变了她自己的指纹会变，
## 不该让道路指纹跟着一起变。
const TERRAIN_NODE_NAME := "TerrainSystem"

## 采集道路结构指纹（单行字符串，可直接贴进日志比对）
static func compute(road: Node) -> String:
	var detail := detail_lines(road)
	var pts := _baked_points(road)
	var start := Vector3.ZERO
	if pts.size() > 0:
		start = pts[0]
	return "采样点=%d 路宽=%s 闭环总长=%s 起点=%s 起始朝向=%s 明细行=%d 明细sha256=%s" % [
		pts.size(),
		_f(_road_width(road)),
		_f(_total_length(pts)),
		_v(start),
		_f(_yaw(pts)),
		detail.size(),
		"\n".join(detail).sha256_text(),
	]

## 指纹的逐行可读版本（带中文标签，便于人工核对差异）
static func detail_lines(road: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var pts := _baked_points(road)
	out.append("核心 采样点=%d 路宽=%s 闭环总长=%s" % [
		pts.size(), _f(_road_width(road)), _f(_total_length(pts))])
	var start := Vector3.ZERO
	if pts.size() > 0:
		start = pts[0]
	out.append("核心 起点=%s 起始朝向=%s" % [_v(start), _f(_yaw(pts))])
	out.append_array(_route_lines(road))
	out.append_array(_geometry_lines(road))
	return out

# ---------------------------------------------------------------- 核心量

static func _has(obj: Object, prop: String) -> bool:
	for p in obj.get_property_list():
		if str(p.get("name", "")) == prop:
			return true
	return false

static func _baked_points(road: Node) -> PackedVector3Array:
	if _has(road, "_baked_points"):
		var v = road.get("_baked_points")
		if v is PackedVector3Array:
			return v
	return PackedVector3Array()

static func _road_width(road: Node) -> float:
	if _has(road, "_road_width"):
		return float(road.get("_road_width"))
	return 0.0

static func _total_length(pts: PackedVector3Array) -> float:
	var total := 0.0
	var n := pts.size()
	for i in range(n):
		total += pts[i].distance_to(pts[(i + 1) % n])
	return total

static func _yaw(pts: PackedVector3Array) -> float:
	if pts.size() < 2:
		return 0.0
	var t := (pts[1] - pts[0]).normalized()
	return atan2(t.x, -t.z)

## 沿路风景带：段数与逐段参数（树种权重/地标类型变了都会体现在这里）
static func _route_lines(road: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if not _has(road, "_route"):
		out.append("风景带 无")
		return out
	var route = road.get("_route")
	if route == null:
		out.append("风景带 未启用")
		return out
	var segs = route.call("get_segments")
	out.append("风景带 段数=%d" % segs.size())
	for i in range(segs.size()):
		var seg: Dictionary = segs[i]
		out.append("风景带[%d] start=%s length=%s landmark=%s spacing=%s" % [
			i,
			_f(float(seg.get("start", 0.0))),
			_f(float(seg.get("length", 0.0))),
			str(seg.get("landmark", "")),
			_f(float(seg.get("landmark_spacing", 0.0))),
		])
	return out

# ---------------------------------------------------------------- 几何量

static func _geometry_lines(road: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var nodes: Array[Node] = []
	_collect(road, nodes)
	var mm := PackedStringArray()
	var mesh := PackedStringArray()
	var label := PackedStringArray()
	var moved := PackedStringArray()
	for n in nodes:
		if n is MultiMeshInstance3D:
			mm.append(_mm_line(n))
		elif n is MeshInstance3D:
			mesh.append(_mesh_line(n))
		elif n is Label3D:
			label.append(_label_line(n))
		elif n is Node3D:
			# 只记录"被挪动过"的普通节点：组件容器是单位变换，
			# 记下来只会让拆分前后的指纹对不上（那不是行为差异）。
			var t: Transform3D = (n as Node3D).global_transform
			if not t.is_equal_approx(Transform3D.IDENTITY):
				moved.append("节点 %s origin=%s" % [str(n.name), _v(t.origin)])
	mm.sort()
	mesh.sort()
	label.sort()
	moved.sort()
	out.append("几何 MultiMesh=%d" % mm.size())
	out.append_array(mm)
	out.append("几何 Mesh=%d" % mesh.size())
	out.append_array(mesh)
	out.append("几何 标签=%d" % label.size())
	out.append_array(label)
	out.append("几何 变换节点=%d" % moved.size())
	out.append_array(moved)
	return out

static func _collect(node: Node, out: Array[Node]) -> void:
	for c in node.get_children():
		if str(c.name) == TERRAIN_NODE_NAME:
			continue
		out.append(c)
		_collect(c, out)

## MultiMesh：一行记清"这一批东西有多少个、分别在哪、什么颜色"
static func _mm_line(n: MultiMeshInstance3D) -> String:
	var mm := n.multimesh
	var ih := 17
	for i in range(mm.instance_count):
		var xf := mm.get_instance_transform(i)
		ih = (ih * 131 + _hash_str(
			_v(xf.origin) + "|" + _v(xf.basis.x) + "|" + _v(xf.basis.y) + "|" + _v(xf.basis.z)
		)) & 0x7fffffff
	return "MultiMesh %s 实例=%d 变换哈希=%d 顶点=%d 颜色=%s" % [
		str(n.name), mm.instance_count, ih, _vertex_count(mm.mesh), _color(n)]

static func _mesh_line(n: MeshInstance3D) -> String:
	return "Mesh %s 顶点=%d 颜色=%s" % [str(n.name), _vertex_count(n.mesh), _color(n)]

static func _label_line(n: Label3D) -> String:
	return "标签 %s 文字=%s" % [str(n.name), (n as Label3D).text]

static func _vertex_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var arr := mesh.surface_get_arrays(0)
	if arr == null or arr[Mesh.ARRAY_VERTEX] == null:
		return 0
	return (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

## 颜色取自 material_override；没有 override 就取网格自带材质的 albedo
static func _color(n: Node3D) -> String:
	var mat: StandardMaterial3D = null
	if n is GeometryInstance3D:
		mat = (n as GeometryInstance3D).material_override as StandardMaterial3D
	if mat == null and n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		if mm.mesh != null:
			mat = mm.mesh.surface_get_material(0) as StandardMaterial3D
	if mat == null:
		return "-"
	var c := mat.albedo_color
	return "%s,%s,%s" % [_f(c.r), _f(c.g), _f(c.b)]

# ---------------------------------------------------------------- 工具

static func _v(v: Vector3) -> String:
	return "%s,%s,%s" % [_f(v.x), _f(v.y), _f(v.z)]

static func _f(v: float) -> String:
	return "%.6f" % v

static func _hash_str(s: String) -> int:
	var h := 5381
	for i in range(s.length()):
		h = ((h * 33) + s.unicode_at(i)) & 0x7fffffff
	return h
