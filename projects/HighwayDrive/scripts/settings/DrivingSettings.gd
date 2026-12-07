extends Node
## 驾驶设置（autoload）：游戏内可调的动力 / 油耗 / 设施 / 视角参数与按键。
##
## ## 为什么单独成一层
## 组件仍然只读 ConfigManager，不各自维护一份"用户偏好"；
## 本模块只保存"与默认值不同的覆盖项"，启动和进入关卡时叠加进 ConfigManager。
## 优先级：game_config.json < 关卡覆盖 < 用户设置（本文件）。
##
## ## 边界
## · 只写用户改过的键，恢复默认 = 清空覆盖并重载基础配置；
## · 设置文件损坏时整体回落默认值，不影响进游戏；
## · 按键直接写入 InputMap（不写 project.godot），启动时重放。

const SAVE_PATH := "user://driving_settings.json"

## 可改绑的动作（顺序即设置页显示顺序）；键盘焦点与菜单导航不属于驾驶动作
const ACTIONS := [
	{"action": "throttle", "label": "油门"},
	{"action": "brake", "label": "刹车 / 倒车"},
	{"action": "steer_left", "label": "左转"},
	{"action": "steer_right", "label": "右转"},
	{"action": "parking_brake", "label": "驻车制动"},
	{"action": "camera_switch", "label": "切换视角"},
	{"action": "interact", "label": "拍照收录"},
	{"action": "pause_game", "label": "暂停"},
]

signal changed(section: String)
signal keys_changed

var _overrides: Dictionary = {}
var _keys: Dictionary = {}
var _default_keys: Dictionary = {}
var _save_timer: Timer

func _ready() -> void:
	_capture_default_keys()
	_load()
	_apply_keys()
	# 主菜单打开设置页时也应看到用户值；Main 进入关卡会先重载基础配置再叠加
	apply_to(ConfigManager)

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.35
	_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS

	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	DebugLogger.log_msg("驾驶设置：覆盖 %d 段，改键 %d 个" % [_overrides.size(), _keys.size()])

# ---------------------------------------------------------------- 配置覆盖

func apply_to(config_manager) -> void:
	if not _overrides.is_empty():
		config_manager.apply_overrides(_overrides)

func get_override(section: String, key: String, default: Variant = null) -> Variant:
	var sec: Dictionary = _overrides.get(section, {})
	return sec.get(key, default)

func has_override(section: String, key: String) -> bool:
	var sec: Dictionary = _overrides.get(section, {})
	return sec.has(key)

## 有效值：用户覆盖 > 当前 ConfigManager（已含关卡覆盖）> 默认值
func get_effective(section: String, key: String, default: Variant = null) -> Variant:
	var sec: Dictionary = _overrides.get(section, {})
	if sec.has(key):
		return sec[key]
	return ConfigManager.get_value(section, key, default)

## 修改单键：立即叠加进 ConfigManager，并发出 changed(section) 供运行中的组件刷新
func set_value(section: String, key: String, value: Variant) -> void:
	var sec: Dictionary = _overrides.get(section, {})
	if sec.has(key) and sec[key] == value:
		return
	sec[key] = value
	_overrides[section] = sec
	ConfigManager.apply_overrides({section: {key: value}})
	_schedule_save()
	changed.emit(section)

## 恢复默认：清空覆盖并重载基础配置（Main 会重新叠加关卡覆盖）
func reset_all() -> void:
	_overrides.clear()
	_keys.clear()
	ConfigManager.reload()
	_restore_default_keys()
	_save()
	changed.emit("reset")

func _schedule_save() -> void:
	if _save_timer != null:
		_save_timer.start()
	else:
		_save()

func _save() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("DrivingSettings: 无法写入 %s" % SAVE_PATH)
		return
	file.store_string(JSON.stringify({
		"overrides": _overrides,
		"keys": _keys,
	}, "\t"))
	file.close()

func _load() -> void:
	_overrides = {}
	_keys = {}
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_warning("DrivingSettings: 设置文件解析失败，使用默认值")
		file.close()
		return
	file.close()
	var data: Dictionary = json.data if json.data is Dictionary else {}
	var ov: Variant = data.get("overrides", {})
	if ov is Dictionary:
		_overrides = ov
	var saved_keys: Variant = data.get("keys", {})
	if saved_keys is Dictionary:
		for action: Variant in saved_keys:
			_keys[str(action)] = int(saved_keys[action])

# ---------------------------------------------------------------- 按键改绑

func _capture_default_keys() -> void:
	_default_keys = {}
	for entry: Dictionary in ACTIONS:
		var action := str(entry["action"])
		var events := InputMap.action_get_events(action)
		for e: InputEvent in events:
			if e is InputEventKey:
				var key := e as InputEventKey
				_default_keys[action] = key.keycode if key.keycode != 0 else key.physical_keycode
				break

func _apply_keys() -> void:
	for action: Variant in _keys:
		_assign_key(str(action), int(_keys[action]))

func _restore_default_keys() -> void:
	for action: Variant in _default_keys:
		_assign_key(str(action), int(_default_keys[action]))

func _assign_key(action: String, keycode: int) -> void:
	InputMap.action_erase_events(action)
	var ev := InputEventKey.new()
	ev.keycode = keycode
	InputMap.action_add_event(action, ev)

func get_key_text(action: String) -> String:
	var events := InputMap.action_get_events(action)
	for e: InputEvent in events:
		if e is InputEventKey:
			var key := e as InputEventKey
			var code := key.keycode if key.keycode != 0 else key.physical_keycode
			return OS.get_keycode_string(code)
	return "—"

## 找冲突：新键已被哪个动作占用（返回中文名，未冲突返回空串）
func find_conflict(action: String, keycode: int) -> String:
	for entry: Dictionary in ACTIONS:
		var other := str(entry["action"])
		if other == action:
			continue
		var events := InputMap.action_get_events(other)
		for e: InputEvent in events:
			if e is InputEventKey:
				var key := e as InputEventKey
				var code := key.keycode if key.keycode != 0 else key.physical_keycode
				if code == keycode:
					return str(entry["label"])
	return ""

## 改绑单个动作；冲突时返回被占用动作的中文名，成功返回空串
func set_key(action: String, keycode: int) -> String:
	var conflict := find_conflict(action, keycode)
	if not conflict.is_empty():
		return conflict
	_assign_key(action, keycode)
	_keys[action] = keycode
	_schedule_save()
	keys_changed.emit()
	return ""

func get_action_label(action: String) -> String:
	for entry: Dictionary in ACTIONS:
		if str(entry["action"]) == action:
			return str(entry["label"])
	return action
