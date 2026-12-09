class_name RunSettlement
extends Node
## 结算协调器：接信号 → 采集本局数据 → 算分 → 写入存储 → 返回结算结果。
##
## 只做编排，不做任何表现：UI 由 ResultPanel 依据 finalize() 的返回值渲染。
## 结算幂等：同一局只 finalize 一次，重复调用返回同一份结果，避免重复弹层与重复发奖。

var _stats: RunStats
var _level_id := "free"
var _goal_meters := 0.0
var _distance_scale := 1.0
var _finalized := false
var _last_result: Dictionary = {}

## vehicle / fuel / tracker / traffic 允许为 null（对应机制被关闭的关卡）
func setup(vehicle: Node, fuel: Node, tracker: Node, level_id: String, goal_meters: float,
		traffic: Node = null, distance_scale: float = 1.0) -> void:
	_level_id = level_id
	_goal_meters = maxf(goal_meters, 0.0)
	_distance_scale = maxf(distance_scale, 0.001)
	_stats = RunStats.new()
	_stats.name = "RunStats"
	add_child(_stats)
	_stats.begin()
	if vehicle != null:
		vehicle.distance_changed.connect(_stats.on_distance)
		vehicle.state_changed.connect(_stats.on_vehicle_state)
	if tracker != null:
		tracker.captured.connect(_stats.on_viewpoint_captured)
	if fuel != null:
		fuel.fuel_changed.connect(_on_fuel_ratio)
	if traffic != null:
		traffic.collided.connect(_stats.on_traffic_collision)

func is_finalized() -> bool:
	return _finalized

## 结束本局并入账。completed = 是否通关（损毁 / 未达标为 false，不给星级）。
func finalize(completed: bool) -> Dictionary:
	if _finalized:
		return _last_result
	_finalized = true
	var stats := _stats.finish()
	var config: Variant = ConfigManager.get_section("scoring", {})
	if not (config is Dictionary):
		config = {}
	var result := ScoreCalculator.evaluate(stats, _goal_meters, completed, config, _distance_scale)
	var applied := ProgressStore.apply_run(_level_id, result)
	for key: String in applied:
		result[key] = applied[key]
	_last_result = result
	return result

func _on_fuel_ratio(ratio: float) -> void:
	_stats.on_fuel_ratio(ratio, float(ConfigManager.get_value("fuel", "capacity", 100.0)))
