class_name RunStats
extends Node
## 本局数据采集器：只累计数值，不产生任何表现。
##
## 由 RunSettlement 创建并连接信号；结算时调用 finish() 取快照。
## 采集期间不访问任何 UI，也不写文件——表现与存储都在别的层。
##
## 采集项：
##   elapsed   本局行驶用时（秒）；游戏暂停时不累计（节点随场景树暂停）
##   distance  已行驶里程（米），取信号里的最大值，避免倒退时里程回退
##   scrapes   刮蹭护栏次数（进入边界碰撞态的次数）
##   collisions 撞上交通车辆的次数（TrafficSystem.collided 信号）
##   captures  本局新收录的观景点数量
##   fuel_used 本局累计耗油（升），按油量比例推算

## VehicleController.State.BOUNDARY_HIT 的取值。
## 这里不引用车辆脚本，避免采集器与车辆互相依赖。
const BOUNDARY_HIT := 1

var _active := false
var _finished := false
var _elapsed := 0.0
var _distance := 0.0
var _scrapes := 0
var _collisions := 0
var _captures := 0
var _fuel_used := 0.0

## 开始新一局采集（重复调用会清零重采）
func begin() -> void:
	_active = true
	_finished = false
	_elapsed = 0.0
	_distance = 0.0
	_scrapes = 0
	_collisions = 0
	_captures = 0
	_fuel_used = 0.0

func _process(delta: float) -> void:
	if _active and not _finished:
		_elapsed += delta

func is_finished() -> bool:
	return _finished

## 里程信号：只取最大值，倒车时里程信号不减小也不放大
func on_distance(meters: float) -> void:
	if meters > _distance:
		_distance = meters

## 车辆状态信号：进入边界碰撞态记一次刮蹭
func on_vehicle_state(state: int) -> void:
	if state == BOUNDARY_HIT:
		_scrapes += 1

## 交通碰撞信号：每命中一次记 1（冷却时间内不会重复发信号）
func on_traffic_collision(_impact_speed: float) -> void:
	_collisions += 1

## 观景点收录信号：本局每收录一次记 1（信号可能重放同一进度，不做去重）
func on_viewpoint_captured(_zone: Dictionary, _count: int, _total: int) -> void:
	_captures += 1

## 油量比例信号：ratio = 剩余比例，capacity = 油箱容量
func on_fuel_ratio(ratio: float, capacity: float) -> void:
	var used := (1.0 - clampf(ratio, 0.0, 1.0)) * maxf(capacity, 0.0)
	if used > _fuel_used:
		_fuel_used = used

## 结束采集并返回快照；重复调用只返回同一份数据，不重复结算
func finish() -> Dictionary:
	_finished = true
	_active = false
	return snapshot()

func snapshot() -> Dictionary:
	return {
		"elapsed": _elapsed,
		"distance": _distance,
		"scrapes": _scrapes,
		"collisions": _collisions,
		"captures": _captures,
		"fuel_used": _fuel_used,
	}
