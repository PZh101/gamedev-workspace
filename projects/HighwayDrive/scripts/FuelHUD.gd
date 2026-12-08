class_name FuelHUD
extends Control
## 燃油 HUD：右下油量条 + 底部中央服务区提示。
##
## 只监听 FuelSystem 的信号；低油/耗尽用颜色区分，加油中在标签后追加文字。
## 挂在 Main 的 $HUD（CanvasLayer）下。

const COLOR_NORMAL := Color(0.72, 0.90, 0.66, 1.0)
const COLOR_LOW := Color(1.0, 0.75, 0.35, 1.0)
const COLOR_EMPTY := Color(1.0, 0.42, 0.36, 1.0)
const COLOR_PROMPT := Color(1.0, 0.95, 0.78, 1.0)

var _fuel: FuelSystem
var _label: Label
var _bar: ProgressBar
var _fill: StyleBoxFlat
var _prompt: Label
var _refueling := false
var _state: FuelSystem.State = FuelSystem.State.NORMAL

## 绑定逻辑层并接好信号（Main 在生成完世界后调用一次）
func bind(fuel: FuelSystem) -> void:
	_fuel = fuel
	_build()
	fuel.fuel_changed.connect(_on_fuel_changed)
	fuel.state_changed.connect(_on_state_changed)
	fuel.refueling_changed.connect(_on_refueling_changed)
	fuel.service_prompt.connect(_on_prompt_changed)
	_on_fuel_changed(fuel.get_ratio())
	_on_state_changed(fuel.state)
	_on_prompt_changed("", false)

func _build() -> void:
	name = "FuelHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 左上：油量标签 + 进度条（速度文字下方），右下角让位给触屏踏板
	var box := VBoxContainer.new()
	box.name = "FuelBox"
	box.anchor_left = 0.0
	box.anchor_right = 0.0
	box.anchor_top = 0.0
	box.anchor_bottom = 0.0
	box.offset_left = 24.0
	box.offset_right = 268.0
	box.offset_top = 58.0
	box.offset_bottom = 132.0
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	_label = Label.new()
	_label.name = "FuelLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_label.add_theme_constant_override("outline_size", 3)
	box.add_child(_label)

	_bar = ProgressBar.new()
	_bar.name = "FuelBar"
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(244.0, 14.0)

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	bg.set_corner_radius_all(4)
	_bar.add_theme_stylebox_override("background", bg)

	_fill = StyleBoxFlat.new()
	_fill.bg_color = COLOR_NORMAL
	_fill.set_corner_radius_all(4)
	_bar.add_theme_stylebox_override("fill", _fill)
	box.add_child(_bar)

	# 底部中央：服务区提示（比观景点提示低一行）
	_prompt = Label.new()
	_prompt.name = "FuelPrompt"
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_left = -400.0
	_prompt.offset_right = 400.0
	_prompt.offset_top = -114.0
	_prompt.offset_bottom = -84.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.add_theme_color_override("font_color", COLOR_PROMPT)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_prompt.add_theme_constant_override("outline_size", 3)
	_prompt.visible = false
	add_child(_prompt)

func _on_fuel_changed(ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	_bar.value = clamped
	var text := "燃油 %d%%" % int(round(clamped * 100.0))
	if _refueling:
		text += " · 加油中"
	elif _state == FuelSystem.State.EMPTY:
		text += " · 动力受限"
	_label.text = text
	_apply_state_color()

func _on_state_changed(state: int) -> void:
	_state = state
	if _fuel != null:
		_on_fuel_changed(_fuel.get_ratio())
	else:
		_apply_state_color()

func _apply_state_color() -> void:
	var color := COLOR_NORMAL
	if _state == FuelSystem.State.LOW:
		color = COLOR_LOW
	elif _state == FuelSystem.State.EMPTY:
		color = COLOR_EMPTY
	_label.add_theme_color_override("font_color", color)
	_fill.bg_color = color

func _on_refueling_changed(active: bool) -> void:
	_refueling = active
	if _fuel != null:
		_on_fuel_changed(_fuel.get_ratio())

func _on_prompt_changed(text: String, visible: bool) -> void:
	_prompt.text = text
	_prompt.visible = visible
