extends Node3D
## 地形系统装配器（**只做装配与转发，不含算法**）。
##
## ## 地形是什么
## 程序化生成丰富地形，不依赖任何外部美术资源：
##   · 基础丘陵：分形噪声（FastNoiseLite）
##   · 高山：大尺度山脉遮罩噪声加权，部分地区隆起为高山
##   · 河谷 / 峡谷：参数化河流曲线开凿谷地，峡谷为窄而深的变体；河面生成水体
##   · 道路走廊：距路近处地形贴合路面高程（随道路起伏），形成路基 / 路堑
##   · 桥位：路面下 Wild 地形落差超过阈值处，走廊自动让位（谷地 + 水体穿过桥下）
##
## ## 为什么拆成组件
## 早期版本把这一个文件写成 585 行，把配置读取、噪声初始化、河流采样、
## 道路距离场、顶点场计算、网格生成、顶点着色全堆在一起。后果是：
## 改一条河流的宽度要翻到文件中间，改色板要翻到文件末尾，改起伏还得先
## 确认噪声初始化顺序没被弄乱——这正是"难以调整"的根因。
## 拆分后：
##   · 尺寸 / 色板 / 配置键 → TerrainConfig（配置快照）+ TerrainConstants（固定尺度）
##   · 噪声                → TerrainNoise
##   · 河流                → TerrainRiverField
##   · 道路距离场          → TerrainRoadField
##   · 高度                → TerrainHeightField
##   · 顶点色              → TerrainPalette
##   · 网格                → TerrainMeshBuilder（地面）+ TerrainWaterBuilder（水面）
##   · 结构指纹            → TerrainSignature（重构前后比对用的纯 CPU 指纹）
## 本文件只剩"按什么顺序装配哪些组件"这一件事。
##
## ## 对外接口保持不变
## generate / sample_height / sample_wild_height / is_bridge_at / is_water
## 的签名与行为与拆分前完全一致，RoadSystem 与 Main.gd 无需改动。
## 由 RoadSystem 持有，在道路曲线生成后调用 generate(road)。

## 地形分帧生成进度（0~1）与阶段文字，RoadSystem 转发给载入页
signal terrain_progress(ratio: float, stage: String)

# ---- 装配出来的组件 ----
var _config: TerrainConfig
var _noise: TerrainNoise
var _rivers: TerrainRiverField
var _road: TerrainRoadField
var _heights: TerrainHeightField
var _palette: TerrainPalette
var _mesh: TerrainMeshBuilder
var _water: TerrainWaterBuilder

## 每帧推进水面波纹动画（shader 时间参数；水面未生成时静默跳过）
func _process(delta: float) -> void:
	if _water != null and _water.shader_material != null:
		var t := float(Time.get_ticks_msec()) * 0.001
		_water.shader_material.set_shader_parameter("time", t)

## 生成入口（协程）：chunk_rows > 0 时把最重的地形网格按行分块摊到多帧，
## 避免进入关卡时一帧内同步生成全部世界造成明显冻结。
func generate(road: Node3D, route = null, chunk_rows := 0) -> void:
	var t0 := Time.get_ticks_msec()
	_config = TerrainConfig.load_all()
	_noise = TerrainNoise.create(_config)
	_rivers = TerrainRiverField.create(_config)
	_road = TerrainRoadField.create(_config)
	_heights = TerrainHeightField.create(_config, _noise, _road, _rivers)
	_palette = TerrainPalette.create(_config, _noise)
	_palette.route = route
	_heights.progress.connect(_on_component_progress)
	add_child(_heights)

	terrain_progress.emit(0.02, "构建距离场")
	_road.build_buckets(road)
	_rivers.build_buckets()
	if chunk_rows > 0:
		await get_tree().process_frame
	_road.build_field(road)
	_road.build_bridges(road, Callable(_heights, "wild_height"), Callable(_rivers, "nearest"))

	_water = TerrainWaterBuilder.new()
	_water.name = "TerrainWaterBuilder"
	add_child(_water)
	_water.build(_rivers, _road, _config)
	terrain_progress.emit(0.1, "河谷与水面")
	if chunk_rows > 0:
		await get_tree().process_frame
	await _heights.build_grid(chunk_rows)

	_mesh = TerrainMeshBuilder.new()
	_mesh.name = "TerrainMeshBuilder"
	add_child(_mesh)
	_mesh.progress.connect(_on_component_progress)
	await _mesh.build(_heights, _palette, chunk_rows)

	terrain_progress.emit(1.0, "地形完成")
	DebugLogger.log_msg("地形生成完成：耗时 %d ms，边长 %.0fm，丘陵高差 %.0fm，山高 %.0fm，河流 %d 条" % [
		Time.get_ticks_msec() - t0, _config.size, _config.hill_scale, _config.mountain_scale, _rivers.rivers.size()])
	_print_signature()

## 组件的进度转发到对外信号（载入页只认 terrain_progress）
func _on_component_progress(ratio: float, stage: String) -> void:
	terrain_progress.emit(ratio, stage)

# ---------------------------------------------------------------- 对外接口

## 查询世界坐标处的地形高度（含道路走廊贴合与河流开凿；植被散布用）
func sample_height(world_pos: Vector3) -> float:
	if _heights == null:
		return 0.0
	return _heights.sample_height(world_pos)

## 不含道路走廊修正的"原始地形"高度（山脉+丘陵+河流开凿；桥梁检测用）
func sample_wild_height(world_pos: Vector3) -> float:
	if _heights == null:
		return 0.0
	return _heights.wild_height(world_pos.x, world_pos.z)

## 该位置是否为桥位（道路跨河谷处，桥梁结构据此生成）
func is_bridge_at(x: float, z: float) -> bool:
	if _road == null:
		return false
	return _road.smooth_bridge_at(x, z) > 0.5

## 该位置是否为水面（植被避开水面）；生成期直接查预计算的河流场
func is_water(x: float, z: float) -> bool:
	if _rivers == null:
		return false
	if _rivers.vertex_dist.size() > 0 and _heights != null and _heights.grid_n > 1:
		var half := _config.size * 0.5
		var i := clampi(int(round((x + half) / _config.cell)), 0, _heights.grid_n - 1)
		var j := clampi(int(round((z + half) / _config.cell)), 0, _heights.grid_n - 1)
		var idx := j * _heights.grid_n + i
		return _rivers.vertex_dist[idx] < _rivers.vertex_water[idx]
	var riv := _rivers.nearest(x, z)
	return not riv.is_empty() and riv["dist"] < riv["water_half"]

# ---------------------------------------------------------------- 结构指纹

## 地形结构指纹（一行字符串）：重构前后逐项比对，用来证明行为没有漂移。
## 覆盖三层噪声参数与固定坐标采样、全部关键配置量、河流条数与参数、
## 高度场定点采样、河道场四项采样、顶点色抽样、网格与水面规模。
func _terrain_signature() -> String:
	return TerrainSignature.compute(self)

## 指纹的逐行可读版本（比签名更详细，带中文标签）
func _dump_detail() -> PackedStringArray:
	return TerrainSignature.detail_lines(self)

## 在生成末尾把指纹打到控制台。纯 CPU 计算，不依赖渲染，
## 因此"同一份代码连跑两次指纹必然一致"可以作为确定性自检。
func _print_signature() -> void:
	print("TERRAIN_SIG ", _terrain_signature())
	for line in _dump_detail():
		print("TERRAIN_DETAIL ", line)
