extends Node
## 关卡管理（自动加载）：
## - 持有当前选择的关卡定义（来自 game_config.json 的 levels 段）
## - 在游戏场景进入前把关卡配置覆盖合并进 ConfigManager
## - 统计里程进度，达到目标时发出 level_completed 信号
## current 为空表示"自由驾驶"（无通关目标）

signal progress_changed(text: String, ratio: float)
signal level_completed

var current: Dictionary = {}

var _goal_meters: float = 0.0
var _meters_per_unit: float = 1.0
var _distance_scale: float = 1.0
var _unit: String = ""
var _completed := false

func start_level(level: Dictionary) -> void:
	current = level
	_completed = false
	_goal_meters = 0.0
	_meters_per_unit = 1.0
	_distance_scale = 1.0
	if not current.is_empty():
		_meters_per_unit = maxf(float(current.get("meters_per_unit", 1.0)), 0.001)
		_distance_scale = maxf(float(current.get("distance_scale", 1.0)), 0.001)
		_goal_meters = float(current.get("goal_value", 0.0)) * _meters_per_unit
		_unit = str(current.get("unit", ""))
	DebugLogger.log_msg("选择关卡：%s" % (current.get("name", "无尽公路") if not current.is_empty() else "无尽公路"))

## 把关卡配置覆盖合并进 ConfigManager（须在游戏场景子节点读取配置前调用）。
## 自由驾驶（无尽公路）走 config 的 endless.overrides：关闭燃油/服务区与倒车，开启车损。
func apply_to(config_manager) -> void:
	var overrides: Dictionary
	if current.is_empty():
		var endless: Dictionary = config_manager.get_section("endless", {})
		overrides = endless.get("overrides", {})
	else:
		overrides = current.get("overrides", {})
	if not overrides.is_empty():
		config_manager.apply_overrides(overrides)

func update_distance(meters: float) -> void:
	if current.is_empty() or _goal_meters <= 0.0 or _completed:
		return
	var display_meters := get_display_meters(meters)
	var goal_value := float(current.get("goal_value", 0.0))
	var ratio := clampf(display_meters / _goal_meters, 0.0, 1.0)
	progress_changed.emit("%s：%s / %s %s（%.0f%%）" % [
		str(current.get("name", "")), _fmt(display_meters / _meters_per_unit), _fmt(goal_value), _unit, ratio * 100.0], ratio)
	if display_meters >= _goal_meters:
		_completed = true
		DebugLogger.log_msg("关卡通关：%s" % str(current.get("name", "")))
		level_completed.emit()

func get_display_meters(meters: float) -> float:
	return meters * _distance_scale

func get_distance_scale() -> float:
	return _distance_scale

func get_goal_meters() -> float:
	return _goal_meters

func is_completed() -> bool:
	return _completed

## 大数缩写：低于 1 万直接显示，否则以"万"为单位保留 1 位小数
func _fmt(v: float) -> String:
	if v < 10000.0:
		return "%.0f" % v
	return "%.1f万" % (v / 10000.0)
