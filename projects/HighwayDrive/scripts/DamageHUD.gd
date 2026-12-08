class_name DamageHUD
extends Control
## 车损 HUD：右下车辆健康条（无尽公路使用；此时没有油量条）。
##
## 只监听 VehicleDamage 的信号，按健康比例换色（绿 → 琥珀 → 红）。
## 挂在 Main 的 $HUD（CanvasLayer）下。

const COLOR_NORMAL := Color(0.72, 0.90, 0.66, 1.0)
const COLOR_WARN := Color(1.0, 0.75, 0.35, 1.0)
const COLOR_DANGER := Color(1.0, 0.42, 0.36, 1.0)

var _damage: VehicleDamage
var _label: Label
var _bar: ProgressBar
var _fill: StyleBoxFlat

func bind(damage: VehicleDamage) -> void:
	_damage = damage
	_build()
	damage.health_changed.connect(_on_health_changed)
	_on_health_changed(damage.get_ratio())

func _build() -> void:
	name = "DamageHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 左上：车辆健康条（速度文字下方），右下角让位给触屏踏板
	var box := VBoxContainer.new()
	box.name = "DamageBox"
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
	_label.name = "DamageLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_label.add_theme_constant_override("outline_size", 3)
	box.add_child(_label)

	_bar = ProgressBar.new()
	_bar.name = "DamageBar"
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

func _on_health_changed(ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	_bar.value = clamped
	var health := clamped * 100.0
	var color := COLOR_NORMAL
	if health <= 30.0:
		color = COLOR_DANGER
	elif health <= 60.0:
		color = COLOR_WARN
	_label.text = "车辆健康 %d%%" % int(round(health))
	_label.add_theme_color_override("font_color", color)
	_fill.bg_color = color
