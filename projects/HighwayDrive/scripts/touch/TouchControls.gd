class_name TouchControls
extends Control
## 触屏驾驶控件：多指跟踪 + 动作分发。
##
## ## 状态流转
##   DISABLED（非触屏 / 配置关闭 / 暂停 / 弹层） ──set_active(true)──▶ IDLE
##   IDLE ──按到按键──▶ HELD { touch_index → TouchButton }
##   HELD ──抬起 / 暂停 / 失焦 / 场景退出──▶ release_all() ──▶ IDLE
##
## ## 边界
## · 每个 touch_index 只绑定一个按键；同一个按键被第二根手指按下时忽略；
## · 按住类（转向/油门/刹车）走 Input.action_press/release；
## · 点按类（暂停/视角/拍照/手刹）走 InputEventAction，复用现有 _unhandled_input；
## · 暂停、结算、设置、失焦、场景退出统一释放，避免油门或转向卡住；
## · 触屏设备忽略模拟鼠标，避免同一手势被处理两次。

const FOCUS_OUT_NOTIFICATIONS := [
	NOTIFICATION_APPLICATION_FOCUS_OUT,
	NOTIFICATION_APPLICATION_PAUSED,
	NOTIFICATION_WM_WINDOW_FOCUS_OUT,
]

static var _instance: TouchControls = null

var _buttons: Array[TouchButton] = []
var _bindings := {}                 # int touch_index -> TouchButton
var _active := false
var _scale := 1.0
var _opacity := 0.55
var _steer_strength := 1.0
var _pedal_strength := 1.0
var _font: Font


## 本机是否具备触屏（设置页据此决定是否显示「触屏虚拟按键」开关）。
## 命令行强制打开虚拟按键时也返回 true，便于桌面调试时验证该设置项。
static func supports_touch() -> bool:
	if OS.get_cmdline_user_args().has("--touch-controls"):
		return true
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()

## 是否应该显示触屏控件：移动端 / 触摸屏自动启用；桌面用 --touch-controls 强制。
## 用户设置（游戏设置 > 触屏虚拟按键）可以关掉；命令行调试参数优先于用户设置。
static func should_enable() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.has("--no-touch-controls"):
		return false
	if not bool(ConfigManager.get_value("touch", "enabled", true)):
		return false
	if args.has("--touch-controls"):
		return true
	if not UserSettings.touch_controls_enabled:
		return false
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


## 供停车环视查询：触点是否落在某个虚拟按键上（避免同一手指既踩踏板又转视角）。
static func point_over_button(point: Vector2) -> bool:
	if _instance == null or not _instance._active:
		return false
	return _instance._button_at(point) != null


func _ready() -> void:
	_instance = self
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = AppFont.get_font()
	if _font == null:
		_font = ThemeDB.fallback_font
	_load_config()
	_build_buttons()
	resized.connect(_layout)
	_layout()
	visible = _active
	set_process_input(_active)


func _exit_tree() -> void:
	release_all()
	if _instance == self:
		_instance = null


func _notification(what: int) -> void:
	if what in FOCUS_OUT_NOTIFICATIONS:
		release_all()


## 配置只在进入场景时读取；调布局改 TouchConstants，调手感改 config/touch。
func _load_config() -> void:
	_scale = clampf(float(ConfigManager.get_value("touch", "button_scale", 1.0)), 0.6, 1.6)
	_opacity = clampf(float(ConfigManager.get_value("touch", "opacity", 0.55)), 0.15, 1.0)
	_steer_strength = clampf(float(ConfigManager.get_value("touch", "steer_strength", 1.0)), 0.1, 1.0)
	_pedal_strength = clampf(float(ConfigManager.get_value("touch", "pedal_strength", 1.0)), 0.1, 1.0)


func _build_buttons() -> void:
	for spec: Dictionary in TouchConstants.build_buttons():
		var button := TouchButton.new()
		button.setup(spec)
		_buttons.append(button)


func _layout() -> void:
	for button in _buttons:
		button.layout(size, _scale)
	queue_redraw()


func _draw() -> void:
	for button in _buttons:
		button.draw(self, _font, _opacity)


## 暂停 / 设置 / 结算 / 返回菜单时由 Main 统一调用。
func set_active(value: bool) -> void:
	if _active == value:
		if not value:
			release_all()
		return
	_active = value
	visible = value
	set_process_input(value)
	if not value:
		release_all()
	else:
		queue_redraw()


func get_button_center(button_id: String) -> Vector2:
	for button in _buttons:
		if button.id == button_id:
			return button.rect.get_center()
	return Vector2.ZERO


func release_all() -> void:
	_bindings.clear()
	for button in _buttons:
		_release(button)


# ---------------------------------------------------------------- 输入

func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)


func _handle_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		if _bindings.has(touch.index):
			return
		var button := _button_at(touch.position)
		if button == null:
			return
		_bind(touch.index, button)
		get_viewport().set_input_as_handled()
	else:
		_release_touch(touch.index)


## 手指滑到另一个转向键时直接换向；滑出所有按键则保持当前转向直到抬起。
func _handle_drag(drag: InputEventScreenDrag) -> void:
	var current: TouchButton = _bindings.get(drag.index)
	if current == null or current.kind != "steer":
		return
	var target := _button_at(drag.position)
	if target == null or target == current or target.kind != "steer":
		return
	_release_touch(drag.index)
	_bind(drag.index, target)
	get_viewport().set_input_as_handled()


func _bind(index: int, button: TouchButton) -> void:
	if button.pressed:
		return
	_bindings[index] = button
	button.pressed = true
	if button.hold:
		Input.action_press(button.action, _strength_for(button))
	else:
		# 既发事件（暂停/视角/拍照走 _unhandled_input），也更新动作状态
		# （驻车在 _physics_process 里轮询 is_action_just_pressed）。
		_send_action(button.action, true)
		Input.action_press(button.action, 1.0)
	queue_redraw()


func _release_touch(index: int) -> void:
	var button: TouchButton = _bindings.get(index)
	if button == null:
		return
	_bindings.erase(index)
	_release(button)


func _release(button: TouchButton) -> void:
	if not button.pressed:
		return
	button.pressed = false
	if button.hold:
		Input.action_release(button.action)
	else:
		_send_action(button.action, false)
		Input.action_release(button.action)
	queue_redraw()


func _button_at(point: Vector2) -> TouchButton:
	for button in _buttons:
		if button.contains(point):
			return button
	return null


func _strength_for(button: TouchButton) -> float:
	return _steer_strength if button.kind == "steer" else _pedal_strength


func _send_action(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)
