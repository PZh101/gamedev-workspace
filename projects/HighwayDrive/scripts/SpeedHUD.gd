extends CanvasLayer
## 左上角车速文字：速度取绝对值显示，倒车与驻车各加一个状态后缀。

@onready var _speed_label: Label = $SpeedLabel

var _speed := 0.0
var _parking := false

func _ready() -> void:
	_refresh()

func on_speed_changed(speed: float) -> void:
	_speed = speed
	_refresh()

func on_parking_changed(active: bool) -> void:
	_parking = active
	_refresh()

## 倒车时车速是负值：表上仍显示正向读数，另加「[倒车]」后缀。
func _refresh() -> void:
	var text := "速度: %d km/h" % roundi(absf(_speed) * 3.6)
	if _speed < -0.2:
		text += "  [倒车]"
	if _parking:
		text += "  [驻车]"
	_speed_label.text = text
