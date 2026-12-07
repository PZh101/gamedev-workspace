class_name FuelTuningPanel
extends TuningPanelBase
## 油耗页签：油耗倍率 / 油箱容量 / 加油速度 / 低油阈值（即时生效）。

var _scale: HSlider
var _capacity: HSlider
var _refuel: HSlider
var _low: HSlider

func _ready() -> void:
	_scale = _add_slider("油耗倍率", 0.2, 3.0, 0.1, _value("drain_scale", 1.0),
		func(v: float) -> String: return "× %.1f" % v,
		func(v: float) -> void: DrivingSettings.set_value("fuel", "drain_scale", v))

	_capacity = _add_slider("油箱容量", 40.0, 200.0, 5.0, _value("capacity", 100.0),
		func(v: float) -> String: return "%.0f L" % v,
		func(v: float) -> void: DrivingSettings.set_value("fuel", "capacity", v))

	_refuel = _add_slider("加油速度", 5.0, 40.0, 1.0, _value("refuel_rate", 18.0),
		func(v: float) -> String: return "%.0f L/s" % v,
		func(v: float) -> void: DrivingSettings.set_value("fuel", "refuel_rate", v))

	_low = _add_slider("低油阈值", 5.0, 50.0, 1.0, _value("low_threshold", 20.0),
		func(v: float) -> String: return "%.0f L" % v,
		func(v: float) -> void: DrivingSettings.set_value("fuel", "low_threshold", v))

	_add_note("油耗倍率越高、加油越慢，越需要留意服务区；油量条会在低油时转琥珀色。")

func refresh() -> void:
	if _scale == null:
		return
	_set_slider_value(_scale, _value("drain_scale", 1.0))
	_set_slider_value(_capacity, _value("capacity", 100.0))
	_set_slider_value(_refuel, _value("refuel_rate", 18.0))
	_set_slider_value(_low, _value("low_threshold", 20.0))

func _value(key: String, fallback: float) -> float:
	return float(DrivingSettings.get_effective("fuel", key, fallback))
