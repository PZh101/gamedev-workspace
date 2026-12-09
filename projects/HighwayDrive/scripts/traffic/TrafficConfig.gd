class_name TrafficConfig
extends RefCounted
## 交通车辆配置的数据源（唯一读取口）。
##
## ## 职责边界
## 只把 `config/game_config.json` 的 `traffic` 段读成带边界保护的字段，
## 不创建节点、不做判定。生成 / 回收 / 碰撞逻辑在 TrafficSystem，
## 单车的外观与位姿在 TrafficVehicle / TrafficModel。
##
## ## 边界保护
## 每一项都夹在合理区间内：密度与距离不为负、速度区间保证 min ≤ max、
## 车型表为空时回退到内置占位车型，避免"配置写错 → 路上没有车 / 车速为负"。

const DEFAULT_TYPES := [
	{"id": "sedan", "length": 4.5, "width": 1.85, "height": 1.45, "model": "",
		"color": [0.72, 0.75, 0.8]},
]

var enabled: bool = true
var density_per_km: float = 10.0
var spawn_ahead_m: float = 320.0
var despawn_behind_m: float = 120.0
var min_gap_m: float = 30.0
var spawn_attempts: int = 4
var speed_min: float = 20.0
var speed_max: float = 32.0
var oncoming_ratio: float = 0.4
## 新生成的车用带 model 的车型（已导入素材）替换占位几何体的概率；0=全占位，1=全模型
var model_replace_ratio: float = 0.6
## 车型表：[{id, length, width, height, model, color}]，model 为空表示用占位几何体
var vehicle_types: Array = []
## 车型表按 model 是否为空分组，供"随机替换"按概率抽取
var model_types: Array = []
var placeholder_types: Array = []
var player_length: float = 4.1
var player_half_width: float = 0.75
## 玩家车质量（kg）；与 traffic.vehicle_types[].mass 一起做一维动量守恒
var player_mass: float = 1400.0
## 恢复系数 0~1：0=完全非弹性（碰后同速），1=完全弹性
var restitution: float = 0.2
var cooldown_s: float = 1.0
# --- 跟车（IDM）参数：决定车流怎么跟车、怎么减速 ---
## 跟车最小间距（米）：车距小于它就强减速
var follow_min_gap_m: float = 6.0
## 车头时距（秒）：期望车距 = 最小间距 + 车速 × 时距
var follow_time_headway_s: float = 1.6
## 跟车最大加速度（m/s²）
var follow_max_accel: float = 2.2
## 跟车舒适减速度（m/s²）：不紧急时最多减这么快
var follow_comfort_decel: float = 3.5
## 跟车紧急制动上限（m/s²）：真实乘用车地板油约 8 m/s²
var follow_emergency_decel: float = 8.0
## 避让触发间距（米）：前车这么近且明显更慢时才考虑换道
var avoid_trigger_gap_m: float = 22.0
## 避让速度差（m/s）：前车比本车慢这么多才算"挡路"
var avoid_speed_margin: float = 4.0
## 换道安全间距（米）：目标车道前后这么近内有车就不换
var lane_change_clear_m: float = 18.0
## 换道冷却（秒）：换完道后多久内不再连着换
var lane_change_cooldown_s: float = 4.0
# --- 碰撞表现参数 ---
## 被撞后失控时的急刹减速度（m/s²）
var impact_brake_decel: float = 9.0
## 被撞偏的横向甩出速度（m/s）
var impact_scatter_mps: float = 0.8
## 侧刮的纵向摩擦掉速比例
var scrape_friction: float = 0.06

func _init() -> void:
	var cfg: Variant = ConfigManager.get_section("traffic", {})
	if not (cfg is Dictionary):
		cfg = {}
	var c: Dictionary = cfg
	enabled = bool(c.get("enabled", true))
	density_per_km = maxf(float(c.get("density_per_km", 10.0)), 0.0)
	spawn_ahead_m = maxf(float(c.get("spawn_ahead_m", 320.0)), 60.0)
	despawn_behind_m = maxf(float(c.get("despawn_behind_m", 120.0)), 20.0)
	min_gap_m = maxf(float(c.get("min_gap_m", 30.0)), 5.0)
	spawn_attempts = clampi(int(c.get("spawn_attempts", 4)), 1, 16)
	var speed_range: Variant = c.get("speed_range_mps", [20.0, 32.0])
	if speed_range is Array and (speed_range as Array).size() >= 2:
		var lo := maxf(float(speed_range[0]), 1.0)
		var hi := maxf(float(speed_range[1]), 1.0)
		speed_min = minf(lo, hi)
		speed_max = maxf(lo, hi)
	oncoming_ratio = clampf(float(c.get("oncoming_ratio", 0.4)), 0.0, 1.0)
	model_replace_ratio = clampf(float(c.get("model_replace_ratio", 0.6)), 0.0, 1.0)
	vehicle_types = _read_types(c.get("vehicle_types", []))
	model_types = []
	placeholder_types = []
	for spec: Dictionary in vehicle_types:
		if str(spec.get("model", "")).is_empty():
			placeholder_types.append(spec)
		else:
			model_types.append(spec)
	var col: Variant = c.get("collision", {})
	if col is Dictionary:
		player_length = maxf(float(col.get("player_length", 4.1)), 1.0)
		player_half_width = maxf(float(col.get("player_half_width", 0.75)), 0.2)
		player_mass = maxf(float(col.get("player_mass", 1400.0)), 100.0)
		restitution = clampf(float(col.get("restitution", 0.2)), 0.0, 1.0)
		cooldown_s = maxf(float(col.get("cooldown_s", 1.0)), 0.0)
	var fol: Variant = c.get("follow", {})
	if fol is Dictionary:
		var f: Dictionary = fol
		follow_min_gap_m = maxf(float(f.get("min_gap_m", 6.0)), 1.0)
		follow_time_headway_s = clampf(float(f.get("time_headway_s", 1.6)), 0.2, 5.0)
		follow_max_accel = clampf(float(f.get("max_accel", 2.2)), 0.2, 10.0)
		follow_comfort_decel = clampf(float(f.get("comfort_decel", 3.5)), 0.2, 20.0)
		follow_emergency_decel = clampf(float(f.get("emergency_decel", 8.0)), 0.2, 20.0)
		avoid_trigger_gap_m = maxf(float(f.get("avoid_trigger_gap_m", 22.0)), 1.0)
		avoid_speed_margin = maxf(float(f.get("avoid_speed_margin", 4.0)), 0.0)
		lane_change_clear_m = maxf(float(f.get("lane_change_clear_m", 18.0)), 1.0)
		lane_change_cooldown_s = maxf(float(f.get("lane_change_cooldown_s", 4.0)), 0.0)
	var imp: Variant = c.get("impact", {})
	if imp is Dictionary:
		var i: Dictionary = imp
		impact_brake_decel = clampf(float(i.get("brake_decel", 9.0)), 0.5, 30.0)
		impact_scatter_mps = clampf(float(i.get("scatter_mps", 0.8)), 0.0, 5.0)
		scrape_friction = clampf(float(i.get("scrape_friction", 0.06)), 0.0, 0.5)

## 生成窗口内应维持的车辆数（密度按窗口长度折算）
func target_count() -> int:
	var window_km := (spawn_ahead_m + despawn_behind_m) / 1000.0
	return maxi(int(round(density_per_km * window_km)), 0)

## 各车道中心的横向偏移（米）：lateral > 0 为玩家同向一侧（右侧）
func lane_centers(road_width: float, lanes: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := maxi(lanes, 2)
	var lane_width := road_width / float(count)
	for k in range(count):
		out.append(-road_width * 0.5 + lane_width * (float(k) + 0.5))
	return out

func _read_types(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for item: Variant in value:
			if not (item is Dictionary):
				continue
			var d: Dictionary = item
			var length := maxf(float(d.get("length", 4.5)), 1.0)
			var width := maxf(float(d.get("width", 1.85)), 0.6)
			var height := maxf(float(d.get("height", 1.45)), 0.6)
			out.append({
				"id": str(d.get("id", "vehicle")),
				"length": length,
				"width": width,
				"height": height,
				"mass": maxf(float(d.get("mass", 1500.0)), 100.0),
				"model": str(d.get("model", "")),
				"color": _read_color(d.get("color", [0.72, 0.75, 0.8])),
			})
	if out.is_empty():
		for item: Variant in DEFAULT_TYPES:
			var d: Dictionary = item
			out.append({
				"id": str(d["id"]),
				"length": float(d["length"]),
				"width": float(d["width"]),
				"height": float(d["height"]),
				"mass": 1500.0,
				"model": str(d["model"]),
				"color": _read_color(d["color"]),
			})
	return out

func _read_color(value: Variant) -> Color:
	if value is Array and (value as Array).size() >= 3:
		return Color(float(value[0]), float(value[1]), float(value[2]))
	return Color(0.72, 0.75, 0.8)
