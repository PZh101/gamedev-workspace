extends CanvasLayer

@onready var _speed_label: Label = $SpeedLabel

func _ready() -> void:
	_speed_label.text = "速度: 0 km/h"

func on_speed_changed(speed: float) -> void:
	_speed_label.text = "速度: %d km/h" % roundi(speed * 3.6)
