extends Node

const CONFIG_PATH := "res://config/game_config.json"

var _data: Dictionary = {}

func _ready() -> void:
	_read()

## 重载基础配置（丢弃关卡覆盖与用户覆盖），供恢复默认 / 切换关卡前调用
func reload() -> void:
	_data = {}
	_read()

func _read() -> void:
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

## 读取顶层整段（如 levels 数组），不要求该段为字典
func get_section(section: String, default: Variant = null) -> Variant:
	return _data.get(section, default)

## 合并关卡配置覆盖（按分组按键级覆盖，不影响未覆盖项）
func apply_overrides(overrides: Dictionary) -> void:
	for section: String in overrides:
		var values: Dictionary = overrides[section]
		if values.is_empty():
			continue
		var sec: Dictionary = _data.get(section, {})
		for key: String in values:
			sec[key] = values[key]
		_data[section] = sec
