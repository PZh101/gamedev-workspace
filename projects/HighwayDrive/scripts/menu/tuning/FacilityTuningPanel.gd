class_name FacilityTuningPanel
extends TuningPanelBase
## 设施页签：服务区数量 / 横向偏移 / 判定半径 / 观景点开关。
## 这些参数在道路生成时使用，改完需要重新生成本关。

var _per_seg: OptionButton
var _lateral: HSlider
var _radius: HSlider
var _viewpoints: CheckButton

func _ready() -> void:
	_per_seg = _add_option("每段服务区", PackedStringArray(["关闭", "1 处", "2 处"]),
		clampi(int(_value("service_per_segment", 1.0)), 0, 2),
		func(index: int) -> void:
			DrivingSettings.set_value("fuel", "service_per_segment", index))

	_lateral = _add_slider("服务区横向偏移", 6.0, 30.0, 0.5, _value("service_lateral_offset", 11.0),
		func(v: float) -> String: return "%.1f m" % v,
		func(v: float) -> void: DrivingSettings.set_value("fuel", "service_lateral_offset", v))

	_radius = _add_slider("服务区判定半径", 10.0, 40.0, 1.0, _value("service_zone_radius", 22.0),
		func(v: float) -> String: return "%.0f m" % v,
		func(v: float) -> void: DrivingSettings.set_value("fuel", "service_zone_radius", v))

	_viewpoints = _add_check("观景点打卡", bool(DrivingSettings.get_effective("viewpoints", "enabled", true)),
		func(on: bool) -> void: DrivingSettings.set_value("viewpoints", "enabled", on))

	_add_note("服务区数量 / 偏移 / 判定半径与观景点开关在道路生成时使用：\n"
		+ "设置后会提示「保存并重新开始本关」，重新生成后生效；其它页签即时生效。")

func refresh() -> void:
	if _per_seg == null:
		return
	_per_seg.select(clampi(int(_value("service_per_segment", 1.0)), 0, 2))
	_set_slider_value(_lateral, _value("service_lateral_offset", 11.0))
	_set_slider_value(_radius, _value("service_zone_radius", 22.0))
	_viewpoints.set_pressed_no_signal(
		bool(DrivingSettings.get_effective("viewpoints", "enabled", true)))

func _value(key: String, fallback: float) -> float:
	return float(DrivingSettings.get_effective("fuel", key, fallback))
