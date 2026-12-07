class_name VehicleTuningPanel
extends TuningPanelBase
## 动力页签：油门加速度 / 最高车速 / 刹车强度 / 倒车限速（即时生效）。

var _throttle: HSlider
var _top_speed: HSlider
var _brake: HSlider
var _reverse: HSlider

func _ready() -> void:
	_throttle = _add_slider("油门加速度", 4.0, 30.0, 0.5, _throttle_value(),
		func(v: float) -> String: return "%.1f m/s²" % v,
		func(v: float) -> void: DrivingSettings.set_value("vehicle", "throttle_rate", v))

	_top_speed = _add_slider("最高车速", 100.0, 500.0, 5.0, _base_speed_value() * 3.6,
		func(v: float) -> String: return "%.0f km/h" % v,
		func(v: float) -> void: DrivingSettings.set_value("vehicle", "base_speed", v / 3.6))

	_brake = _add_slider("刹车强度", 10.0, 50.0, 1.0, _brake_value(),
		func(v: float) -> String: return "%.0f m/s²" % v,
		func(v: float) -> void: DrivingSettings.set_value("vehicle", "brake_rate", v))

	_reverse = _add_slider("倒车限速", 5.0, 60.0, 1.0, _reverse_value() * 3.6,
		func(v: float) -> String: return "%.0f km/h" % v,
		func(v: float) -> void: DrivingSettings.set_value("vehicle", "reverse_max_speed", v / 3.6))

	_add_note("动力参数即时生效；最高车速按 km/h 显示，内部仍以 m/s 计算。")

func refresh() -> void:
	if _throttle == null:
		return
	_set_slider_value(_throttle, _throttle_value())
	_set_slider_value(_top_speed, _base_speed_value() * 3.6)
	_set_slider_value(_brake, _brake_value())
	_set_slider_value(_reverse, _reverse_value() * 3.6)

# ---------------------------------------------------------------- 有效值

func _throttle_value() -> float:
	return float(DrivingSettings.get_effective("vehicle", "throttle_rate",
		_tuning_default("engines", "engine", "throttle_rate", 12.0)))

func _brake_value() -> float:
	return float(DrivingSettings.get_effective("vehicle", "brake_rate",
		_tuning_default("brakes", "brake", "brake_rate", 22.0)))

func _base_speed_value() -> float:
	return float(DrivingSettings.get_effective("vehicle", "base_speed", 113.9))

func _reverse_value() -> float:
	return float(DrivingSettings.get_effective("vehicle", "reverse_max_speed", 8.0))

## 当前装备的发动机 / 刹车参数（没有用户覆盖时作为滑条默认值）
func _tuning_default(group: String, item_key: String, param: String, fallback: float) -> float:
	var equipped: Dictionary = ConfigManager.get_value("tuning_shop", "equipped", {})
	var table: Dictionary = ConfigManager.get_value("tuning_shop", group, {})
	var item: Dictionary = table.get(str(equipped.get(item_key, "stock")), {})
	return float(item.get(param, fallback))
