class_name ViewpointHUD
extends Control
## 观景点 HUD：底部操作提示 / 中央收录卡片 / 右上收集进度。
##
## 只监听 ViewpointTracker 的信号做表现，不参与任何判定；
## 逻辑层看不到本类的存在。挂在 Main 的 $HUD（CanvasLayer）下。

const COLOR_PROMPT := Color(1.0, 0.95, 0.78, 1.0)
const COLOR_PROGRESS := Color(0.86, 0.92, 0.84, 1.0)
const CARD_HOLD := 1.6
const CARD_FADE := 0.5

var _prompt: Label
var _progress: Label
var _card: PanelContainer
var _card_title: Label
var _card_sub: Label
var _card_tween: Tween

## 绑定逻辑层并接好信号（Main 在生成完世界后调用一次）
func bind(tracker: ViewpointTracker) -> void:
	_build()
	tracker.prompt_changed.connect(_on_prompt_changed)
	tracker.progress_changed.connect(_on_progress_changed)
	tracker.captured.connect(_on_captured)
	_on_prompt_changed("", false)

func _build() -> void:
	name = "ViewpointHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 右上：收集进度
	_progress = Label.new()
	_progress.name = "ViewpointProgress"
	_progress.anchor_left = 1.0
	_progress.anchor_right = 1.0
	_progress.offset_left = -280.0
	_progress.offset_right = -24.0
	_progress.offset_top = 20.0
	_progress.offset_bottom = 50.0
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress.add_theme_font_size_override("font_size", 20)
	_progress.add_theme_color_override("font_color", COLOR_PROGRESS)
	_progress.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_progress.add_theme_constant_override("outline_size", 3)
	_progress.text = ""
	add_child(_progress)

	# 底部中央：进圈/停车提示
	_prompt = Label.new()
	_prompt.name = "ViewpointPrompt"
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_left = -400.0
	_prompt.offset_right = 400.0
	_prompt.offset_top = -156.0
	_prompt.offset_bottom = -126.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.add_theme_color_override("font_color", COLOR_PROMPT)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_prompt.add_theme_constant_override("outline_size", 3)
	_prompt.visible = false
	add_child(_prompt)

	# 中央：收录成功卡片（淡入停留后淡出）
	_card = PanelContainer.new()
	_card.name = "ViewpointCard"
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 0.5
	_card.anchor_bottom = 0.5
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.offset_left = -260.0
	_card.offset_right = 260.0
	_card.add_theme_stylebox_override("panel", MenuUI.panel_style())
	_card.modulate = Color(1, 1, 1, 0)
	_card.visible = false
	add_child(_card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_card.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	_card_title = Label.new()
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_title.add_theme_font_size_override("font_size", 30)
	_card_title.add_theme_color_override("font_color", MenuUI.COL_ACCENT)
	box.add_child(_card_title)

	_card_sub = Label.new()
	_card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_sub.add_theme_font_size_override("font_size", 18)
	_card_sub.add_theme_color_override("font_color", Color(0.82, 0.88, 0.82, 1.0))
	box.add_child(_card_sub)

func _on_prompt_changed(text: String, visible: bool) -> void:
	_prompt.text = text
	_prompt.visible = visible

func _on_progress_changed(text: String) -> void:
	_progress.text = text

func _on_captured(zone: Dictionary, count: int, total: int) -> void:
	_card_title.text = "已收录 · %s" % str(zone.get("label", ""))
	_card_sub.text = "观景点 %d/%d" % [count, total]
	_card.visible = true
	_card.modulate = Color(1, 1, 1, 1)
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	_card_tween = create_tween()
	_card_tween.tween_interval(CARD_HOLD)
	_card_tween.tween_property(_card, "modulate:a", 0.0, CARD_FADE)
	_card_tween.tween_callback(_on_card_faded)

func _on_card_faded() -> void:
	_card.visible = false
