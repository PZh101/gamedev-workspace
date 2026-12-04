extends CanvasLayer

@onready var _speed_label: Label = $SpeedLabel

var _parking := false

func _ready() -> void:
	_speed_label.text = "速度: 0 km/h"

func on_speed_changed(speed: float) -> void:
	_speed_label.text = "速度: %d km/h" % roundi(speed * 3.6)
	if _parking:
		_speed_label.text += "  [驻车]"

func on_parking_changed(active: bool) -> void:
	_parking = active
	# 立即刷新一次后缀，避免等到下一帧速度信号
	var current := _speed_label.text
	var base := current.trim_suffix("  [驻车]")
	_speed_label.text = base + ("  [驻车]" if _parking else "")
