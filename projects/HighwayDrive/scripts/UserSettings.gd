extends Node
## 用户设置（autoload）：显示模式 / 垂直同步 / 窗口尺寸 / 音量。
## 即时生效，并持久化到 user://settings.json。

const SAVE_PATH := "user://settings.json"
const WINDOW_SIZES := [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]

var display_mode := 0        # 0=窗口 1=全屏 2=无边框全屏
var vsync_enabled := true
var window_size_index := 0   # WINDOW_SIZES 下标，仅窗口模式生效
var master_volume := 0.8     # 主音量（0~1），加载后广播给 AudioManager
var touch_controls_enabled := true  # 触屏虚拟按键（仅触屏设备生效，Android 默认开）

signal master_volume_changed(value: float)

func _ready() -> void:
	_load()
	_apply_all()

func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply_master_volume()
	_save()
	master_volume_changed.emit(master_volume)

func _apply_master_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
		AudioServer.set_bus_mute(bus, master_volume <= 0.001)

func set_display_mode(mode: int) -> void:
	display_mode = clampi(mode, 0, 2)
	_apply_display_mode()
	_apply_window_size()
	_save()

func set_vsync(enabled: bool) -> void:
	vsync_enabled = enabled
	_apply_vsync()
	_save()

func set_window_size(index: int) -> void:
	window_size_index = clampi(index, 0, WINDOW_SIZES.size() - 1)
	_apply_window_size()
	_save()

## 触屏虚拟按键开关：只影响下次进入驾驶场景时的创建（TouchControls.should_enable）。
func set_touch_controls(enabled: bool) -> void:
	touch_controls_enabled = enabled
	_save()

func reset_to_defaults() -> void:
	display_mode = 0
	vsync_enabled = true
	window_size_index = 0
	master_volume = 0.8
	touch_controls_enabled = true
	_apply_all()
	_save()
	master_volume_changed.emit(master_volume)

func _apply_all() -> void:
	_apply_display_mode()
	_apply_vsync()
	_apply_window_size()
	_apply_master_volume()

func _apply_display_mode() -> void:
	match display_mode:
		0: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		1: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		2: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _apply_vsync() -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)

func _apply_window_size() -> void:
	if display_mode == 0 and window_size_index >= 0 and window_size_index < WINDOW_SIZES.size():
		DisplayServer.window_set_size(WINDOW_SIZES[window_size_index])

func _save() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("UserSettings: 无法写入 %s" % SAVE_PATH)
		return
	file.store_string(JSON.stringify({
		"display_mode": display_mode,
		"vsync_enabled": vsync_enabled,
		"window_size_index": window_size_index,
		"master_volume": master_volume,
		"touch_controls_enabled": touch_controls_enabled,
	}, "\t"))
	file.close()

func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_warning("UserSettings: 设置文件解析失败，使用默认值")
		file.close()
		return
	file.close()
	var data: Dictionary = json.data if json.data is Dictionary else {}
	display_mode = clampi(int(data.get("display_mode", 0)), 0, 2)
	vsync_enabled = bool(data.get("vsync_enabled", true))
	window_size_index = clampi(int(data.get("window_size_index", 0)), 0, WINDOW_SIZES.size() - 1)
	master_volume = clampf(float(data.get("master_volume", 0.8)), 0.0, 1.0)
	touch_controls_enabled = bool(data.get("touch_controls_enabled", true))
