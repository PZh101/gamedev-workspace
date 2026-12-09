class_name FuelSystem
extends Node
## 燃油逻辑（纯状态机，不碰 UI / 网格）。
##
## ## 状态流转
##   NORMAL ──油量≤low_threshold──▶ LOW ──油量耗尽──▶ EMPTY
##   EMPTY 仅能在服务区停稳加油后回升（离开服务区时先回到 NORMAL 区间再判低油）。
##
## ## 消耗
##   drain/s = base_drain + speed_drain·(速度/基准速度) + throttle_drain·油门量，
##   静止或加油中不消耗。数值全部来自 config.json 的 fuel 段。
##
## ## 加油
##   停在服务区半径内（车速≤stop_speed_max）自动以 refuel_rate/s 加油；
##   满油或驶离即停。逻辑只发信号，提示文案与进度条由 FuelHUD 负责。
##
## ## 边界条件
##   · 油量夹在 [0, capacity]，不会为负；
##   · 同一服务区可反复补给，不做一次性限制；
##   · 车速为 0 与“停在服务区外”都不触发加油。

signal fuel_changed(ratio: float)
signal state_changed(state: State)
signal refueling_changed(active: bool)
signal service_prompt(text: String, visible: bool)

enum State { NORMAL, LOW, EMPTY }

var state: State = State.NORMAL

var _zones: Array = []
var _fuel := 50.0
var _capacity := 50.0
var _base_drain := 0.0004
var _speed_drain := 0.0012
var _throttle_drain := 0.00125
var _drain_scale := 1.0
var _refuel_rate := 0.75
var _low_threshold := 6.0
var _stop_speed_max := 1.0
var _base_speed := 50.0
var _refueling := false
var _in_zone: Dictionary = {}
var _prompt_text := ""
var _prompt_visible := false

func _ready() -> void:
	DrivingSettings.changed.connect(_on_driving_settings_changed)

func setup(zones: Array) -> void:
	_zones = zones
	_load_config()
	_fuel = _capacity
	_refueling = false
	_in_zone = {}
	state = State.NORMAL
	_set_prompt("", false)
	fuel_changed.emit(get_ratio())
	state_changed.emit(state)
	refueling_changed.emit(false)

func _load_config() -> void:
	_capacity = maxf(float(ConfigManager.get_value("fuel", "capacity", 50.0)), 1.0)
	_base_drain = float(ConfigManager.get_value("fuel", "base_drain", 0.0004))
	_speed_drain = float(ConfigManager.get_value("fuel", "speed_drain", 0.0012))
	_throttle_drain = float(ConfigManager.get_value("fuel", "throttle_drain", 0.00125))
	_drain_scale = maxf(float(ConfigManager.get_value("fuel", "drain_scale", 1.0)), 0.0)
	_refuel_rate = maxf(float(ConfigManager.get_value("fuel", "refuel_rate", 0.75)), 0.0)
	_stop_speed_max = float(ConfigManager.get_value("fuel", "stop_speed_max", 1.0))
	_base_speed = maxf(float(ConfigManager.get_value("vehicle", "base_speed", 50.0)), 1.0)
	# 低油阈值不能超过油箱容量，否则一开局就是低油
	_low_threshold = clampf(float(ConfigManager.get_value("fuel", "low_threshold", 6.0)), 0.0, _capacity)

## 设置页改动后重读油耗参数；油量不重置，只把超出新容量的部分裁掉
func apply_settings() -> void:
	_load_config()
	_fuel = minf(_fuel, _capacity)
	_update_state()
	fuel_changed.emit(get_ratio())

func _on_driving_settings_changed(section: String) -> void:
	if section == "fuel" or section == "vehicle" or section == "all" or section == "reset":
		apply_settings()

## 每物理帧调用：扣油 / 服务区加油 / 状态判定
func update(delta: float, pos: Vector3, speed: float, throttle: float) -> void:
	_in_zone = _find_zone(pos)
	var stopped := speed <= _stop_speed_max
	var want_refuel := not _in_zone.is_empty() and stopped and _fuel < _capacity
	var ratio_before := get_ratio()

	if want_refuel:
		_fuel = minf(_fuel + _refuel_rate * delta, _capacity)
	elif speed > _stop_speed_max:
		var speed_ratio := clampf(speed / _base_speed, 0.0, 1.0)
		var drain := (_base_drain + _speed_drain * speed_ratio
			+ _throttle_drain * clampf(throttle, 0.0, 1.0)) * _drain_scale
		_fuel = maxf(_fuel - drain * delta, 0.0)

	if absf(get_ratio() - ratio_before) > 0.0001:
		fuel_changed.emit(get_ratio())
	_update_state()
	_update_refueling(want_refuel)
	_update_prompt(stopped)

func get_ratio() -> float:
	return _fuel / _capacity

func is_empty() -> bool:
	return state == State.EMPTY

## 当前所在服务区（不在任何服务区时为空字典）
func _find_zone(pos: Vector3) -> Dictionary:
	for zone in _zones:
		var c: Vector3 = zone["center"]
		var d := Vector2(c.x - pos.x, c.z - pos.z).length()
		if d <= float(zone["radius"]):
			return zone
	return {}

func _update_state() -> void:
	var next := State.NORMAL
	if _fuel <= 0.001:
		next = State.EMPTY
	elif _fuel <= _low_threshold:
		next = State.LOW
	if next != state:
		state = next
		state_changed.emit(state)

func _update_refueling(active: bool) -> void:
	if active == _refueling:
		return
	_refueling = active
	refueling_changed.emit(active)

func _update_prompt(stopped: bool) -> void:
	if _in_zone.is_empty():
		_set_prompt("", false)
	elif _fuel >= _capacity:
		_set_prompt("服务区 · 油量已满", true)
	elif stopped:
		_set_prompt("服务区 · 加油中 %d%%" % int(round(get_ratio() * 100.0)), true)
	else:
		_set_prompt("服务区 · 停稳后自动加油", true)

func _set_prompt(text: String, visible: bool) -> void:
	if text == _prompt_text and visible == _prompt_visible:
		return
	_prompt_text = text
	_prompt_visible = visible
	service_prompt.emit(text, visible)
