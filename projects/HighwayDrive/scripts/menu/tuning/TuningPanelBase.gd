class_name TuningPanelBase
extends VBoxContainer
## 调参页签的基类：统一"标签 + 控件 + 数值"的行布局与刷新约定。
## 子类只负责建自己的行，数值读写一律经过 DrivingSettings。

func _init() -> void:
	add_theme_constant_override("separation", 10)

## 子类覆盖：恢复默认后把控件值同步回有效值
func refresh() -> void:
	pass

func _add_slider(label_text: String, min_value: float, max_value: float, step: float,
		value: float, formatter: Callable, on_changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(_row_label(label_text))

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.custom_minimum_size = Vector2(320.0, 34.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value = value
	row.add_child(slider)

	var value_label := MenuUI.style_label(Label.new(), 18, MenuUI.COL_TEXT_DIM)
	value_label.custom_minimum_size = Vector2(116.0, 0.0)
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.text = str(formatter.call(value))
	row.add_child(value_label)

	add_child(row)
	slider.set_meta("value_label", value_label)
	slider.set_meta("formatter", formatter)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = str(formatter.call(v))
		on_changed.call(v))
	return slider

func _set_slider_value(slider: HSlider, value: float) -> void:
	if slider == null:
		return
	slider.set_value_no_signal(value)
	var formatter: Callable = slider.get_meta("formatter")
	var value_label: Label = slider.get_meta("value_label")
	value_label.text = str(formatter.call(value))

func _add_option(label_text: String, items: PackedStringArray, selected: int,
		on_selected: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(_row_label(label_text))

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(220.0, 42.0)
	for i in range(items.size()):
		opt.add_item(items[i], i)
	MenuUI.style_button(opt, 18)
	opt.select(clampi(selected, 0, maxi(items.size() - 1, 0)))
	row.add_child(opt)

	add_child(row)
	opt.item_selected.connect(func(index: int) -> void: on_selected.call(index))
	return opt

func _add_check(label_text: String, pressed: bool, on_toggled: Callable) -> CheckButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(_row_label(label_text))

	var check := CheckButton.new()
	check.button_pressed = pressed
	check.add_theme_font_size_override("font_size", 18)
	row.add_child(check)

	add_child(row)
	check.toggled.connect(func(on: bool) -> void: on_toggled.call(on))
	return check

func _add_note(text: String) -> Label:
	var note := MenuUI.style_label(Label.new(), 16, MenuUI.COL_TEXT_DIM)
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	return note

func _row_label(text: String) -> Label:
	var lbl := MenuUI.style_label(Label.new(), 20)
	lbl.text = text
	lbl.custom_minimum_size = Vector2(180.0, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lbl
