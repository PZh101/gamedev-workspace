class_name KeyBindingPanel
extends TuningPanelBase
## 按键页签：逐个动作改绑键盘按键，冲突时提示占用动作；Esc 取消。

var _rows: Dictionary = {}
var _capture_action := ""
var _status: Label

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	for entry: Dictionary in DrivingSettings.ACTIONS:
		var action := str(entry["action"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		row.add_child(_row_label(str(entry["label"])))

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(200.0, 32.0)
		MenuUI.style_button(btn, 17)
		btn.pressed.connect(_begin_capture.bind(action))
		row.add_child(btn)
		add_child(row)
		_rows[action] = btn

	_status = _add_note("点右侧按键再按新键即可改绑；Esc 取消，已被占用的按键会提示。")
	_refresh_rows()

func refresh() -> void:
	_refresh_rows()

func _begin_capture(action: String) -> void:
	_capture_action = action
	_status.text = "请按下「%s」的新按键…（Esc 取消）" % DrivingSettings.get_action_label(action)
	_refresh_rows()

func _input(event: InputEvent) -> void:
	if _capture_action.is_empty() or not is_visible_in_tree():
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE:
		_capture_action = ""
		_status.text = "已取消改键"
		_refresh_rows()
		get_viewport().set_input_as_handled()
		return
	var code := key.keycode if key.keycode != 0 else key.physical_keycode
	var label := DrivingSettings.get_action_label(_capture_action)
	var conflict := DrivingSettings.set_key(_capture_action, code)
	if conflict.is_empty():
		_status.text = "已将「%s」改为 %s" % [label, OS.get_keycode_string(code)]
	else:
		_status.text = "该键已用于「%s」，请换一个" % conflict
	_capture_action = ""
	_refresh_rows()
	get_viewport().set_input_as_handled()

func _refresh_rows() -> void:
	for action: Variant in _rows:
		var btn: Button = _rows[action]
		if _capture_action == str(action):
			btn.text = "按下新键…"
		else:
			btn.text = DrivingSettings.get_key_text(str(action))
