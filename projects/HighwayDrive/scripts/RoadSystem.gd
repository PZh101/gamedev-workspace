extends Node3D
## 道路系统装配器（**只做装配与转发，不含几何**）。
##
## ## 道路是什么
## 沿一条闭环曲线生成一整条高速公路：路面与标线、跨谷桥梁、路侧植被、
## 按风景段布置的地标、每隔一段距离立一块的地名路牌。
##
## ## 为什么拆成组件
## 早期版本把这个文件写成 1000+ 行，把路面网格、桥梁结构、树木草花、
## 地标造型、路牌文字全堆在一起。后果是：
## 改一个树种权重要翻遍全文件；调标线宽度得在大段生成代码里找那一行；
## 换一批路牌地名还得先确认没碰乱随机数序列——这正是"难以调整"的根因。
## 拆分后：
##   · 外观常量            → RoadConstants
##   · 确定性随机流        → RoadRandom
##   · 共享路基上下文      → RoadContext
##   · 路面 + 标线 + 纵断面 → RoadSurface
##   · 桥梁                → RoadBridges
##   · 山体隧道            → RoadTunnels
##   · 树木 + 草花散布      → RoadVegetation
##   · 地标                → RoadLandmarks
##   · 路牌 + 地名表        → RoadSigns / RoadLocationNames
## 本文件只剩"按什么顺序装配哪些组件"这一件事。
##
## ## 对外接口保持不变
## generate / sample_road / get_scenery_label / get_road_width /
## get_baked_points / get_start_point / get_start_yaw 与 generation_progress 信号
## 的签名与行为与拆分前完全一致，Main.gd 与 VehicleController.gd 无需改动。

## 世界分帧生成进度（0~1）与当前阶段文字，Main 的载入页订阅此信号
signal generation_progress(ratio: float, stage: String)

const TerrainSystemScript := preload("res://scripts/TerrainSystem.gd")
const ScenicRouteScript := preload("res://scripts/ScenicRoute.gd")

# ---- 装配出来的组件 ----
var _surface: RoadSurface
var _arrows: RoadArrows
var _bridges: RoadBridges
var _tunnels: RoadTunnels
var _vegetation: RoadVegetation
var _landmarks: RoadLandmarks
var _signs: RoadSigns
var _viewpoints: RoadViewpoints
var _services: RoadServices

## 各组件共享的**同一份**路基：采样点 / 路宽 / 风景带 / 地形引用。
## 组件之间不互相持有引用，只共享这份上下文，
## 这样增删一个组件不会牵动其它组件的取点方式。
var _ctx := RoadContext.new()

var _curve: Curve3D
var _baked_points: PackedVector3Array = PackedVector3Array()
var _road_width: float = 12.0
var _terrain  # TerrainSystem 实例（在 _build_ground 中创建）
var _route  # ScenicRoute 实例（按里程分段的风景带，纯数据模块）

func generate() -> void:
	_assemble_parts()
	_road_width = ConfigManager.get_value("road", "width", 12.0)
	var sample_count: int = ConfigManager.get_value("road", "sample_count", 400)
	var amp: float = ConfigManager.get_value("road", "curvature_amplitude", 0.02)
	var radius := float(ConfigManager.get_value("road", "radius", 400.0))

	_curve = Curve3D.new()
	var elev_y := RoadSurface.elevation_profile(sample_count)
	for i in range(sample_count):
		var theta := TAU * float(i) / float(sample_count)
		var r := radius * (1.0 + amp * sin(3.0 * theta))
		_curve.add_point(Vector3(r * cos(theta), elev_y[i], r * sin(theta)))

	_curve.bake_interval = 3.0
	_baked_points = _curve.get_baked_points()
	_ctx.set_points(_baked_points, _road_width)
	_setup_route()
	_set_progress(0.05, "规划路线")
	# 分帧生成：把地形、植被、地标等重活摊到多帧，避免进入关卡时一帧冻结
	await _build_ground()
	_set_progress(0.75, "地形完成")
	await get_tree().process_frame
	_surface.build(_ctx)
	_arrows.build(_ctx)
	_set_progress(0.82, "铺设路面")
	await get_tree().process_frame
	_vegetation.build_trees(_ctx)
	_set_progress(0.88, "栽种树林")
	await get_tree().process_frame
	_vegetation.build_scatter(_ctx)
	_set_progress(0.93, "散布花草")
	await get_tree().process_frame
	_landmarks.build(_ctx)
	_bridges.build(_ctx)
	_tunnels.build(_ctx)
	_signs.build(_ctx)
	_viewpoints.build(_ctx)
	_services.build(_ctx)
	_set_progress(0.98, "安置地标")
	await get_tree().process_frame
	_set_progress(1.0, "即将进入")
	DebugLogger.log_msg("道路生成完成，采样点 %d 个" % _baked_points.size())
	# 纯 CPU 结构指纹：与渲染无关，拆分前后逐项比对即可判定行为是否漂移
	print("ROAD_SIG ", get_structure_signature())

## 装配组件节点（只做装配：每个组件自己往自己身上挂网格）
func _assemble_parts() -> void:
	_surface = RoadSurface.new()
	_surface.name = "RoadSurface"
	add_child(_surface)

	_arrows = RoadArrows.new()
	_arrows.name = "RoadArrows"
	add_child(_arrows)

	_bridges = RoadBridges.new()
	_bridges.name = "RoadBridges"
	add_child(_bridges)

	_tunnels = RoadTunnels.new()
	_tunnels.name = "RoadTunnels"
	add_child(_tunnels)

	_vegetation = RoadVegetation.new()
	_vegetation.name = "RoadVegetation"
	add_child(_vegetation)

	_landmarks = RoadLandmarks.new()
	_landmarks.name = "RoadLandmarks"
	add_child(_landmarks)

	_signs = RoadSigns.new()
	_signs.name = "RoadSigns"
	add_child(_signs)

	_viewpoints = RoadViewpoints.new()
	_viewpoints.name = "RoadViewpoints"
	add_child(_viewpoints)

	_services = RoadServices.new()
	_services.name = "RoadServices"
	add_child(_services)

func _set_progress(ratio: float, stage: String) -> void:
	generation_progress.emit(clampf(ratio, 0.0, 1.0), stage)

## 地形进度（0~1）映射到总进度 0.08~0.75 区间
func _on_terrain_progress(ratio: float, stage: String) -> void:
	_set_progress(0.08 + ratio * 0.67, stage)

## 沿路风景带：按里程把闭环切成若干风景段（森林 / 雪 / 峡谷 / 湖 / 村 …）
func _setup_route() -> void:
	_route = ScenicRouteScript.new()
	_ctx.route = _route
	_route.setup(_ctx.total_length(), ConfigManager.get_section("scenic_route", {}))
	if _ctx.route_ready():
		DebugLogger.log_msg("沿路风景带：整圈 %.0fm，共 %d 段" % [
			_ctx.total_length(), _route.get_segments().size()])
	else:
		DebugLogger.log_msg("沿路风景带：未启用，使用原有全局植被")

## 用程序化起伏地形替代整块平面草地；走廊内自动压平，行车逻辑不受影响
func _build_ground() -> void:
	var terrain := TerrainSystemScript.new()
	terrain.name = "TerrainSystem"
	add_child(terrain)
	terrain.terrain_progress.connect(_on_terrain_progress)
	var chunk_rows: int = int(ConfigManager.get_value("terrain", "build_chunk_rows", 16))
	await terrain.generate(self, _route, chunk_rows)
	_terrain = terrain
	_ctx.terrain = terrain

# ---------------------------------------------------------------- 对外接口

## 查询世界坐标处的道路信息（最近点 / 切线 / 法线 / 横向偏移）
func sample_road(world_pos: Vector3) -> Dictionary:
	return _ctx.sample(world_pos)

## 当前里程处所属风景段的说明文字（未启用风景带时为空）
func get_scenery_label(distance: float) -> String:
	if not _ctx.route_ready():
		return ""
	return _route.label_at(distance)

## 当前路段的天气文案（中控屏用）：{primary, secondary}，未就绪时返回空串
func get_scenery_weather(distance: float) -> Dictionary:
	if not _ctx.route_ready():
		return {"primary": "", "secondary": ""}
	return _route.weather_at(distance)

func get_road_width() -> float:
	return _road_width

## 地形系统实例（供 RoadSurfaceState 查水面；未生成时为 null）
func get_terrain():
	return _terrain

## 沿路风景带实例（供 RoadSurfaceState 查雪段；未启用时为 null）
func get_route():
	return _route

## 观景点纯数据列表（供 ViewpointTracker 消费；未生成时为空数组）
func get_viewpoints() -> Array:
	return _viewpoints.get_viewpoints() if _viewpoints != null else []

## 服务区纯数据列表（供 FuelSystem 消费；未生成时为空数组）
func get_services() -> Array:
	return _services.get_services() if _services != null else []

## 闭环总长（米）：设施导航按沿路里程取最近点
func get_route_length() -> float:
	return _ctx.total_length()

## 供 TerrainSystem 等模块读取道路采样点
func get_baked_points() -> PackedVector3Array:
	return _baked_points

func get_start_point() -> Vector3:
	if _baked_points.is_empty():
		return Vector3.ZERO
	return _baked_points[0]

func get_start_yaw() -> float:
	if _baked_points.size() < 2:
		return 0.0
	var tangent := (_baked_points[1] - _baked_points[0]).normalized()
	return atan2(tangent.x, -tangent.z)

# ---------------------------------------------------------------- 结构指纹

## 道路结构指纹（单行字符串）：重构前后逐项比对，用来证明行为没有漂移。
## 覆盖中心线采样点 / 路宽 / 闭环总长 / 起点朝向 / 沿路风景带分段，
## 以及每一类生成物的实例数、实例变换哈希、网格顶点、颜色与路牌文字。
## 纯 CPU 计算，不依赖渲染，因此"同一份代码连跑两次指纹必然一致"。
func get_structure_signature() -> String:
	return RoadSignature.compute(self)

## 指纹的逐行可读版本（比签名更详细，带中文标签）
func get_structure_detail() -> PackedStringArray:
	return RoadSignature.detail_lines(self)
