class_name TerrainConfig
extends RefCounted
## 地形配置读取与类型转换（**唯一配置数据源**）。
##
## ## 为什么需要它
## config/game_config.json 里的值都是 JSON 类型（数组、字典），
## 读出来必须转成 Godot 类型才能用。以前这段转换长在 TerrainSystem.gd 顶部，
## 十几个模块各自去 ConfigManager 取值，既重复又容易取错 key。
## 现在统一在这里读一次、存成有类型的字段，其它组件只认这份快照。
##
## ## 什么时候读
## 只在 `TerrainSystem.generate()` 开头读一次——**不能**在 `_init()` 或
## 节点构造期读，因为关卡覆盖（LevelManager.apply_overrides）在进关卡前
## 才会写进 ConfigManager，早读会拿到未覆盖的旧值。

# ---- 网格与道路走廊 ----
var size: float = 2400.0          ## 地形网格边长（米）
var cell: float = 20.0            ## 地形网格顶点间距（米）
var inner: float = 30.0           ## 距路 inner 米以内完全贴合路面
var outer: float = 70.0           ## 距路 outer 米以外完全恢复野地
var gain_dist: float = 500.0      ## 距路多少米内把丘陵 / 远山逐渐抬起
var flat_dist: float = 0.0        ## 路侧保持低平开阔的距离（米）
var field_step: float = 48.0      ## 道路距离场的格子边长（米）
var ring_radius: float = 2000.0   ## 闭环公路半径（距离场覆盖外的解析兜底）
# ---- 起伏 ----
var hill_scale: float = 26.0      ## 基础丘陵最大高差（米）
var mountain_scale: float = 85.0  ## 高山最大高差（米）
var mountain_power: float = 1.5   ## 山脉遮罩的指数（越大山越尖锐）
# ---- 桥与河 ----
var bridge_threshold: float = 6.0 ## 路面高于野地多少米才算"跨谷建桥"
var bank_width: float = 80.0      ## 河岸沙土带宽度（米）
var water_surface_lift: float = 0.0  ## 水面高于河床的高度（米）：0 = 与地面高程零距离（渲染面另有 6cm 下沉）
# ---- 色板 ----
var grass_colors: Array = []      ## 草地色板（多段 RGB 之间线性插值）
var dirt_color: Color = Color(0.44, 0.37, 0.25)
var rock_color: Color = Color(0.42, 0.41, 0.40)
var sand_color: Color = Color(0.63, 0.56, 0.40)
var water_color: Color = Color(0.16, 0.36, 0.52)
# ---- 噪声 ----
var noise_seed: int = 74321            ## 地形噪声种子（改数值即换一套山形水系）
var noise_frequency: float = 0.0012    ## 基础丘陵频率
var mountain_frequency: float = 0.0007 ## 山脉遮罩频率
# ---- 河流原始参数 ----
var rivers: Array = []  ## 每条河流：{type, cross_axis, center_ratio, wiggle_*, bed_*, full_width, water_half_width}

## 从 ConfigManager 读取全部地形配置，返回一份带类型的快照
static func load_all() -> TerrainConfig:
	var c := TerrainConfig.new()
	c.size = float(ConfigManager.get_value("road", "ground_size", 2400.0))
	c.cell = float(ConfigManager.get_value("terrain", "cell_size", 20.0))
	c.inner = float(ConfigManager.get_value("terrain", "flatten_inner", 30.0))
	c.outer = float(ConfigManager.get_value("terrain", "flatten_outer", 70.0))
	c.gain_dist = float(ConfigManager.get_value("terrain", "hill_gain_distance", 500.0))
	c.flat_dist = float(ConfigManager.get_value("terrain", "flat_distance", 0.0))
	c.ring_radius = float(ConfigManager.get_value("road", "radius", 2000.0))
	c.hill_scale = float(ConfigManager.get_value("terrain", "height_scale", 26.0))
	c.mountain_scale = float(ConfigManager.get_value("terrain", "mountain_height", 85.0))
	c.mountain_power = float(ConfigManager.get_value("terrain", "mountain_power", 1.5))
	c.field_step = float(ConfigManager.get_value("terrain", "distance_field_step", 48.0))
	c.bridge_threshold = float(ConfigManager.get_value("bridge", "height_threshold", 6.0))
	c.bank_width = float(ConfigManager.get_value("terrain", "river_bank_width", 80.0))
	c.water_surface_lift = float(ConfigManager.get_value("terrain", "water_surface_lift", 0.0))
	c.grass_colors = ConfigManager.get_value("terrain", "grass_colors", [
		[0.30, 0.50, 0.24], [0.44, 0.52, 0.26], [0.20, 0.40, 0.22]
	])
	c.dirt_color = _color("terrain", "dirt_color", Color(0.44, 0.37, 0.25))
	c.rock_color = _color("terrain", "rock_color", Color(0.42, 0.41, 0.40))
	c.sand_color = _color("terrain", "sand_color", Color(0.63, 0.56, 0.40))
	c.water_color = _color("terrain", "water_color", Color(0.16, 0.36, 0.52))
	c.noise_seed = int(ConfigManager.get_value("terrain", "noise_seed", 74321))
	c.noise_frequency = float(ConfigManager.get_value("terrain", "noise_frequency", 0.0012))
	c.mountain_frequency = float(ConfigManager.get_value("terrain", "mountain_frequency", 0.0007))
	c.rivers = ConfigManager.get_value("terrain", "rivers", [
		{"type": "river", "cross_axis": "x", "center_ratio": 0.35, "wiggle_amp": 250.0,
			"wiggle_count": 2, "phase": 0.0, "bed_base": -5.0, "bed_amp": 3.0,
			"full_width": 170.0, "water_half_width": 14.0},
		{"type": "canyon", "cross_axis": "z", "center_ratio": 0.65, "wiggle_amp": 180.0,
			"wiggle_count": 3, "phase": 1.7, "bed_base": -8.0, "bed_amp": 5.0,
			"full_width": 80.0, "water_half_width": 10.0},
	])
	return c

## 读取颜色配置（JSON 数组 [r, g, b]，分量 0~1）
static func _color(section: String, key: String, fallback: Color) -> Color:
	var value: Array = ConfigManager.get_value(section, key, [fallback.r, fallback.g, fallback.b])
	if value.size() < 3:
		return fallback
	return Color(float(value[0]), float(value[1]), float(value[2]))
