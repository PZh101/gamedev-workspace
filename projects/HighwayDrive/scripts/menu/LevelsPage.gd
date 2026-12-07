class_name LevelsPage
extends Control
## 二级页：关卡选择。关卡卡片来自 config/game_config.json 的 levels 段，另含"无尽公路"。

signal level_selected(level: Dictionary)
signal back_requested

const CARD_SIZE := Vector2(700.0, 104.0)

var _first_card: Button
var _cards: Array[Button] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var back := _make_back_button()
	back.pressed.connect(func() -> void: back_requested.emit())
	add_child(back)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 布局容器不拦截鼠标，避免遮挡左上角的返回按钮
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title := MenuUI.style_label(Label.new(), 44)
	title.text = "选择关卡"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := MenuUI.style_label(Label.new(), 20, MenuUI.COL_TEXT_DIM)
	subtitle.text = "每种关卡拥有独立的地形、风景序列与驾驶目标"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 12.0)
	vbox.add_child(spacer)

	var levels: Array = ConfigManager.get_section("levels", [])
	if levels.is_empty():
		push_warning("LevelsPage: 配置中未找到 levels 段，仅提供无尽公路")
	var cards: Array[Button] = []
	for level: Dictionary in levels:
		cards.append(_make_level_card(vbox, level))
	cards.append(_make_level_card(vbox, {}))
	_first_card = cards[0]
	_cards = cards

## 供自动化验收脚本调用：以与玩家点击完全相同的路径触发第 index 张关卡卡片
## （走按钮自身的 pressed 信号，因此与真人点击是同一条代码路径）
func press_card(index: int) -> void:
	if index < 0 or index >= _cards.size():
		return
	_cards[index].pressed.emit()

func focus_first() -> void:
	if _first_card != null:
		_first_card.grab_focus()

func _make_level_card(parent: Container, level: Dictionary) -> Button:
	var is_free := level.is_empty()
	var btn := Button.new()
	btn.custom_minimum_size = CARD_SIZE
	btn.focus_mode = Control.FOCUS_ALL
	var styles: Dictionary = MenuUI.card_styles()
	for key in ["normal", "hover", "pressed", "focus"]:
		btn.add_theme_stylebox_override(key, styles[key])

	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 30.0
	inner.offset_right = -26.0
	inner.offset_top = 14.0
	inner.offset_bottom = -14.0
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", 6)
	btn.add_child(inner)

	var name_label := MenuUI.style_label(Label.new(), 28)
	name_label.text = "无尽公路" if is_free else str(level.get("name", "未命名"))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(name_label)

	var desc := "无目标无尽行驶 · 无油耗与服务区 · 撞护栏按车速掉健康，归零结束" if is_free \
		else "%s　·　目标 %s%s" % [str(level.get("desc", "")),
			_fmt_goal(float(level.get("goal_value", 0.0))), str(level.get("unit", ""))]
	var desc_label := MenuUI.style_label(Label.new(), 19, MenuUI.COL_TEXT_DIM)
	desc_label.text = desc
	desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(desc_label)

	btn.pressed.connect(func() -> void: AudioManager.play_ui("click"))
	btn.pressed.connect(func() -> void: level_selected.emit(level))
	parent.add_child(btn)
	return btn

func _make_back_button() -> Button:
	var back := Button.new()
	back.text = "‹  返回"
	back.position = Vector2(28.0, 24.0)
	back.custom_minimum_size = Vector2(120.0, 44.0)
	MenuUI.style_button(back, 20)
	return back

func _fmt_goal(v: float) -> String:
	if v < 10000.0:
		return "%.0f" % v
	return "%.1f万" % (v / 10000.0)
