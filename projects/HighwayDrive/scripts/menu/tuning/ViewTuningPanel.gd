class_name ViewTuningPanel
extends TuningPanelBase
## 视角页签：默认视角 / 视野 FOV / 追尾机位 / 停车环视灵敏度与缩放。

var _default_view: OptionButton
var _fov: HSlider
var _chase_distance: HSlider
var _chase_height: HSlider
var _look_sens: HSlider
var _look_zoom: CheckButton
var _offset := Vector3(0.0, 2.8, 5.5)

func _ready() -> void:
	_offset = CockpitConfig.vec3("camera", "chase_offset", Vector3(0.0, 2.8, 5.5))

	_default_view = _add_option("默认视角", PackedStringArray(["驾驶舱", "追尾全景"]),
		1 if bool(DrivingSettings.get_effective("camera", "default_chase", false)) else 0,
		func(index: int) -> void:
			DrivingSettings.set_value("camera", "default_chase", index == 1))

	_fov = _add_slider("视野 FOV", 55.0, 100.0, 1.0,
		float(DrivingSettings.get_effective("camera", "fov", 78.0)),
		func(v: float) -> String: return "%.0f°" % v,
		func(v: float) -> void: DrivingSettings.set_value("camera", "fov", v))

	_chase_distance = _add_slider("追尾距离", 3.0, 10.0, 0.1, _offset.z,
		func(v: float) -> String: return "%.1f m" % v,
		func(v: float) -> void:
			_offset.z = v
			_save_offset())

	_chase_height = _add_slider("追尾高度", 1.0, 5.0, 0.1, _offset.y,
		func(v: float) -> String: return "%.1f m" % v,
		func(v: float) -> void:
			_offset.y = v
			_save_offset())

	_look_sens = _add_slider("环视灵敏度", 0.3, 2.5, 0.1,
		float(DrivingSettings.get_effective("camera", "look_sensitivity", 1.0)),
		func(v: float) -> String: return "× %.1f" % v,
		func(v: float) -> void: DrivingSettings.set_value("camera", "look_sensitivity", v))

	_look_zoom = _add_check("环视滚轮缩放",
		bool(DrivingSettings.get_effective("camera", "look_zoom", true)),
		func(on: bool) -> void: DrivingSettings.set_value("camera", "look_zoom", on))

	_add_note("默认视角在下次进入驾驶时生效；FOV 与追尾机位即时生效。\n"
		+ "驻车停稳后按住鼠标右键即可环视，滚轮缩放。")

func refresh() -> void:
	if _fov == null:
		return
	_offset = CockpitConfig.vec3("camera", "chase_offset", Vector3(0.0, 2.8, 5.5))
	_default_view.select(1 if bool(DrivingSettings.get_effective("camera", "default_chase", false)) else 0)
	_set_slider_value(_fov, float(DrivingSettings.get_effective("camera", "fov", 78.0)))
	_set_slider_value(_chase_distance, _offset.z)
	_set_slider_value(_chase_height, _offset.y)
	_set_slider_value(_look_sens, float(DrivingSettings.get_effective("camera", "look_sensitivity", 1.0)))
	_look_zoom.set_pressed_no_signal(
		bool(DrivingSettings.get_effective("camera", "look_zoom", true)))

func _save_offset() -> void:
	DrivingSettings.set_value("camera", "chase_offset", [_offset.x, _offset.y, _offset.z])
