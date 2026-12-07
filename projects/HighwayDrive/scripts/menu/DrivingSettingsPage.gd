class_name DrivingSettingsPage
extends Control
## 驾驶设置页：主菜单与游戏内暂停菜单共用。
## 五个页签（动力 / 油耗 / 设施 / 按键 / 视角）+ 恢复默认 / 重新开始 / 完成。
##
## 参数改动即时写入 DrivingSettings（自动持久化并通知运行中的组件）；
## 服务区分布与观景点开关在道路生成时使用，需要重新开始本关。

signal close_requested
signal restart_requested

## 由游戏内暂停菜单创建时置 true，才显示「保存并重新开始本关」
var in_game := false

const TAB_NAMES := ["动力", "油耗", "设施", "按键", "视角"]

var _panels: Array[TuningPanelBase] = []
var _tabs: Array[Button] = []
var _status: Label
var _restart_btn: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuUI.apply_theme(self)

	# 游戏内打开时压暗场景，主菜单里保留背景
	if in_game:
		var dim := ColorRect.new()
		dim.color = Color(0.0, 0.0, 0.0, 0.5)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(dim)

	var back := Button.new()
	back.text = "‹  返回"
	back.position = Vector2(28.0, 24.0)
	back.custom_minimum_size = Vector2(120.0, 44.0)
	MenuUI.style_button(back, 20)
	back.pressed.connect(func() -> void: close_requested.emit())
	add_child(back)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	var panel_style := MenuUI.panel_style()
	# 游戏内场景/车机屏在面板后面，必须完全不透明（直接赋整色，避免嵌套属性写入失效）
	panel_style.bg_color = Color(MenuUI.COL_PANEL_BG.r, MenuUI.COL_PANEL_BG.g,
		MenuUI.COL_PANEL_BG.b, 1.0)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var title := MenuUI.style_label(Label.new(), 34)
	title.text = "驾驶设置"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	vbox.add_child(_build_tabs())

	var body := ScrollContainer.new()
	body.custom_minimum_size = Vector2(760.0, 340.0)
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.follow_focus = true
	vbox.add_child(body)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 0)
	body.add_child(stack)
	_build_panels(stack)

	_status = MenuUI.style_label(Label.new(), 16, MenuUI.COL_TEXT_DIM)
	_status.text = "设置即时生效并自动保存"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_status)

	vbox.add_child(_build_actions())

	_add_hint(vbox)
	_select_tab(0)

func focus_first() -> void:
	if not _tabs.is_empty():
		_tabs[0].grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_requested.emit()
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- 构建

func _build_tabs() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for i in range(TAB_NAMES.size()):
		var btn := Button.new()
		btn.text = TAB_NAMES[i]
		btn.custom_minimum_size = Vector2(126.0, 44.0)
		btn.toggle_mode = true
		MenuUI.style_button(btn, 19)
		btn.pressed.connect(_select_tab.bind(i))
		row.add_child(btn)
		_tabs.append(btn)
	return row

func _build_panels(host: VBoxContainer) -> void:
	_panels.append(VehicleTuningPanel.new())
	_panels.append(FuelTuningPanel.new())
	_panels.append(FacilityTuningPanel.new())
	_panels.append(KeyBindingPanel.new())
	_panels.append(ViewTuningPanel.new())
	for p: TuningPanelBase in _panels:
		p.visible = false
		host.add_child(p)

func _build_actions() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)

	var reset := Button.new()
	reset.text = "恢复默认"
	reset.custom_minimum_size = Vector2(150.0, 44.0)
	MenuUI.style_button(reset, 19)
	reset.pressed.connect(_on_reset)
	row.add_child(reset)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_restart_btn = Button.new()
	_restart_btn.text = "保存并重新开始本关"
	_restart_btn.custom_minimum_size = Vector2(240.0, 44.0)
	MenuUI.style_button(_restart_btn, 19)
	_restart_btn.visible = in_game
	_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	row.add_child(_restart_btn)

	var done := Button.new()
	done.text = "完成"
	done.custom_minimum_size = Vector2(130.0, 44.0)
	MenuUI.style_button(done, 19, true)
	done.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(done)
	return row

func _add_hint(host: VBoxContainer) -> void:
	var hint := MenuUI.style_label(Label.new(), 15, MenuUI.COL_TEXT_DIM)
	hint.text = "动力 / 油耗 / 按键 / 视角即时生效；服务区分布与观景点开关需重新生成本关。\n" \
		+ "驻车停稳后按住鼠标右键可绕车环视，滚轮缩放。"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.add_child(hint)

func _select_tab(index: int) -> void:
	for i in range(_tabs.size()):
		# 手动管理按下态：避免 ButtonGroup 在程序化切换时残留旧页签的高亮
		_tabs[i].set_pressed_no_signal(i == index)
		_tabs[i].text = ("▸ " + TAB_NAMES[i]) if i == index else TAB_NAMES[i]
		if i < _panels.size():
			_panels[i].visible = i == index

func _on_reset() -> void:
	DrivingSettings.reset_all()
	for p: TuningPanelBase in _panels:
		p.refresh()
	_status.text = "已恢复默认设置"
