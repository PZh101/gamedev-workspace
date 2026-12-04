extends Node

var _enabled: bool = false

func _ready() -> void:
	_enabled = ConfigManager.get_value("debug", "enabled", false)

func log_msg(msg: String) -> void:
	if _enabled:
		print("[HighwayDrive] ", msg)
