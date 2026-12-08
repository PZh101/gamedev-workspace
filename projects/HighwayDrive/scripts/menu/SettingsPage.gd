class_name SettingsPage
extends Control
## 二级页：游戏设置。显示模式 / 窗口尺寸 / 垂直同步，即时生效并持久化。

signal back_requested

var _display_opt: OptionButton
var _size_opt: OptionButton
var _vsync_check: CheckButton
var _touch_check: CheckButton
var _volume_slider: HSlider
var _volume_value: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var back := _make_back_button()
	back.pressed.connect(func() -> void: back_requested.emit())
	add_child(back)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 布局容器不拦截鼠标，避免遮挡左上角的返回按钮
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuUI.panel_style())
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	panel.add_child(vbox)

	var title := MenuUI.style_label(Label.new(), 38)
	title.text = "游戏设置"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# 显示模式
	_display_opt = OptionButton.new()
	_display_opt.custom_minimum_size = Vector2(220.0, 46.0)
	_display_opt.add_item("窗口")
	_display_opt.add_item("全屏")
	_display_opt.add_item("无边框全屏")
	MenuUI.style_button(_display_opt, 20)
	_display_opt.item_selected.connect(func(index: int) -> void:
		UserSettings.set_display_mode(index)
		_refresh())
	_add_row(vbox, "显示模式", _display_opt)

	# 窗口尺寸（仅窗口模式可用）
	_size_opt = OptionButton.new()
	_size_opt.custom_minimum_size = Vector2(220.0, 46.0)
	for size: Vector2i in UserSettings.WINDOW_SIZES:
		_size_opt.add_item("%d × %d" % [size.x, size.y])
	MenuUI.style_button(_size_opt, 20)
	_size_opt.item_selected.connect(func(index: int) -> void:
		UserSettings.set_window_size(index))
	_add_row(vbox, "窗口尺寸", _size_opt)

	# 垂直同步
	_vsync_check = CheckButton.new()
	_vsync_check.toggled.connect(func(on: bool) -> void: UserSettings.set_vsync(on))
	_add_row(vbox, "垂直同步", _vsync_check)

	# 触屏虚拟按键：只在触屏设备（Android / 触摸屏电脑）显示，桌面不出现该项。
	# 关闭后下次进入驾驶场景不再创建虚拟按键，桌面键鼠操作不受影响。
	if TouchControls.supports_touch():
		_touch_check = CheckButton.new()
		_touch_check.toggled.connect(func(on: bool) -> void: UserSettings.set_touch_controls(on))
		_add_row(vbox, "触屏虚拟按键", _touch_check)

	# 主音量（即时生效，拖动即听见变化）
	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 18)
	var volume_lbl := MenuUI.style_label(Label.new(), 22)
	volume_lbl.text = "主音量"
	volume_lbl.custom_minimum_size = Vector2(160.0, 0.0)
	volume_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	volume_row.add_child(volume_lbl)
	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 1.0
	_volume_slider.step = 0.05
	_volume_slider.custom_minimum_size = Vector2(260.0, 40.0)
	_volume_slider.value_changed.connect(func(value: float) -> void:
		UserSettings.set_master_volume(value)
		_update_volume_label(value))
	volume_row.add_child(_volume_slider)
	_volume_value = MenuUI.style_label(Label.new(), 20, MenuUI.COL_TEXT_DIM)
	_volume_value.custom_minimum_size = Vector2(64.0, 0.0)
	_volume_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	volume_row.add_child(_volume_value)
	vbox.add_child(volume_row)

	# 恢复默认
	var reset_row := HBoxContainer.new()
	reset_row.alignment = BoxContainer.ALIGNMENT_END
	var reset_btn := Button.new()
	reset_btn.text = "恢复默认"
	reset_btn.custom_minimum_size = Vector2(150.0, 44.0)
	MenuUI.style_button(reset_btn, 20)
	reset_btn.pressed.connect(func() -> void:
		UserSettings.reset_to_defaults()
		_refresh())
	reset_row.add_child(reset_btn)
	vbox.add_child(reset_row)

	var note := MenuUI.style_label(Label.new(), 16, MenuUI.COL_TEXT_DIM)
	note.text = "设置即时生效（触屏虚拟按键下次进入驾驶时生效），并自动保存到本地（user://settings.json）"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(note)

	_refresh()

func focus_first() -> void:
	if _display_opt != null:
		_display_opt.grab_focus()

func _refresh() -> void:
	if _display_opt == null:
		return
	_display_opt.select(UserSettings.display_mode)
	_size_opt.select(UserSettings.window_size_index)
	_size_opt.disabled = UserSettings.display_mode != 0
	_vsync_check.button_pressed = UserSettings.vsync_enabled
	if _touch_check != null:
		_touch_check.button_pressed = UserSettings.touch_controls_enabled
	_volume_slider.set_value_no_signal(UserSettings.master_volume)
	_update_volume_label(UserSettings.master_volume)

func _update_volume_label(value: float) -> void:
	_volume_value.text = "%d%%" % int(round(value * 100.0))

func _add_row(parent: VBoxContainer, label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var lbl := MenuUI.style_label(Label.new(), 22)
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(160.0, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)

func _make_back_button() -> Button:
	var back := Button.new()
	back.text = "‹  返回"
	back.position = Vector2(28.0, 24.0)
	back.custom_minimum_size = Vector2(120.0, 44.0)
	MenuUI.style_button(back, 20)
	return back
