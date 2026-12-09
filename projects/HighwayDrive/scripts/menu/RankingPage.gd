class_name RankingPage
extends Control
## 二级页：历史排名。每局结算写入 SQLite，进入页面时查询 Top 20。

signal back_requested

const PAGE_LIMIT := 20
const COLUMNS := [64.0, 150.0, 100.0, 100.0, 120.0, 100.0, 180.0]
const HEADERS := ["排名", "关卡", "得分", "星级", "里程", "用时", "日期"]

var _filter := ""
var _rows_box: VBoxContainer
var _first_filter: Button
var _filter_group := ButtonGroup.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var back := _make_back_button()
	back.pressed.connect(func() -> void: back_requested.emit())
	add_child(back)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuUI.panel_style())
	panel.custom_minimum_size = Vector2(1040.0, 0.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := MenuUI.style_label(Label.new(), 42)
	title.text = "历史排名"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := MenuUI.style_label(Label.new(), 18, MenuUI.COL_TEXT_DIM)
	subtitle.text = "本机 SQLite 记录 · 每局结算自动入榜 · Top %d" % PAGE_LIMIT
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)

	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 10)
	filters.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(filters)
	for item: Dictionary in _filter_items():
		var btn := Button.new()
		btn.text = str(item["label"])
		btn.toggle_mode = true
		btn.button_group = _filter_group
		btn.custom_minimum_size = Vector2(132.0, 42.0)
		MenuUI.style_button(btn, 18)
		var filter_id := str(item["id"])
		btn.toggled.connect(func(on: bool) -> void:
			if on:
				_filter = filter_id
				_refresh())
		filters.add_child(btn)
		if _first_filter == null:
			_first_filter = btn
			btn.button_pressed = true

	vbox.add_child(_make_row(HEADERS, true))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(930.0, 400.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 4)
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows_box)

	var note := MenuUI.style_label(Label.new(), 15, Color(0.45, 0.52, 0.62))
	note.text = "数据来源：user://progress.db　·　中断退出的对局不会入榜"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(note)

func focus_first() -> void:
	_refresh()
	if _first_filter != null:
		_first_filter.grab_focus()

func _refresh() -> void:
	if _rows_box == null:
		return
	for child in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()
	var rows: Array = ProgressStore.get_rankings(_filter, PAGE_LIMIT)
	if rows.is_empty():
		var empty := MenuUI.style_label(Label.new(), 20, MenuUI.COL_TEXT_DIM)
		empty.text = "暂无历史成绩，完成一局后会自动记录。"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size = Vector2(0.0, 80.0)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rows_box.add_child(empty)
		return
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var values := [
			str(i + 1),
			str(row.get("level_name", row.get("level_id", ""))),
			"%d" % roundi(float(row.get("total_score", 0.0)) * 100.0),
			_stars(int(row.get("stars", 0)), int(row.get("completed", 0)) != 0),
			"%.1f km" % (float(row.get("distance", 0.0)) / 1000.0),
			_fmt_time(float(row.get("elapsed", 0.0))),
			_fmt_date(str(row.get("created_at", ""))),
		]
		var line := _make_row(values, false)
		if i < 3:
			for label: Label in line.get_children():
				label.add_theme_color_override("font_color", MenuUI.COL_ACCENT)
		_rows_box.add_child(line)

func _filter_items() -> Array:
	var items: Array = [{"id": "", "label": "全部"}]
	for level: Dictionary in ConfigManager.get_section("levels", []):
		items.append({
			"id": str(level.get("id", "")),
			"label": str(level.get("name", "")),
		})
	items.append({"id": "free", "label": "无尽公路"})
	return items

func _make_row(values: Array, header: bool) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS.size()
	grid.add_theme_constant_override("h_separation", 18)
	grid.custom_minimum_size = Vector2(922.0, 34.0)
	for i in range(COLUMNS.size()):
		var label := MenuUI.style_label(Label.new(), 17,
			MenuUI.COL_TEXT_DIM if header else MenuUI.COL_TEXT)
		label.text = str(values[i]) if i < values.size() else ""
		label.custom_minimum_size = Vector2(float(COLUMNS[i]), 0.0)
		if i >= 2:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(label)
	return grid

func _stars(count: int, completed: bool) -> String:
	if not completed:
		return "—"
	var filled := clampi(count, 0, 3)
	return "★".repeat(filled) + "☆".repeat(3 - filled)

func _fmt_time(seconds: float) -> String:
	var total := maxi(0, int(round(seconds)))
	var hours := total / 3600
	var minutes := (total % 3600) / 60
	var secs := total % 60
	if hours > 0:
		return "%d:%02d:%02d" % [hours, minutes, secs]
	return "%d:%02d" % [minutes, secs]

func _fmt_date(value: String) -> String:
	return value.substr(0, 16) if value.length() >= 16 else value

func _make_back_button() -> Button:
	var back := Button.new()
	back.text = "‹  返回"
	back.position = Vector2(28.0, 24.0)
	back.custom_minimum_size = Vector2(120.0, 44.0)
	MenuUI.style_button(back, 20)
	return back
