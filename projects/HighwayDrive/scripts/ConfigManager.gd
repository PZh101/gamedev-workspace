extends Node

const CONFIG_PATH := "res://config/game_config.json"

var _data: Dictionary = {}

func _ready() -> void:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("ConfigManager: 无法读取配置文件 %s" % CONFIG_PATH)
		return

	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	file.close()
	if err != OK:
		push_error("ConfigManager: JSON 解析失败，行 %d：%s" % [json.get_error_line(), json.get_error_message()])
		return

	_data = json.data

func get_value(section: String, key: String, default: Variant = null) -> Variant:
	var sec: Dictionary = _data.get(section, {})
	return sec.get(key, default)
