class_name TouchButton
extends RefCounted
## 单个虚拟按键：数据 + 命中测试 + 绘制。
## 不持有任何游戏状态，也不直接发输入——输入分发统一由 TouchControls 负责。

var id := ""
var action := ""
var label := ""
var hold := false
var kind := ""          # steer / pedal / utility
var font_size := 24
var anchor := Vector2.ZERO
var offset := Vector2.ZERO
var design_size := Vector2.ONE

var rect := Rect2()
var pressed := false

var _style: StyleBoxFlat


func setup(spec: Dictionary) -> void:
	id = str(spec.get("id", ""))
	action = str(spec.get("action", ""))
	label = str(spec.get("label", ""))
	hold = bool(spec.get("hold", false))
	kind = str(spec.get("kind", ""))
	font_size = int(spec.get("font_size", 24))
	anchor = spec.get("anchor", Vector2.ZERO)
	offset = spec.get("offset", Vector2.ZERO)
	design_size = spec.get("size", Vector2.ONE)


func layout(view_size: Vector2, scale: float) -> void:
	var origin := Vector2(view_size.x * anchor.x, view_size.y * anchor.y)
	rect = Rect2(origin + offset * scale, design_size * scale)


func contains(point: Vector2) -> bool:
	return rect.has_point(point)


func draw(ci: CanvasItem, font: Font, opacity: float) -> void:
	var style := _get_style()
	var bg := TouchConstants.COL_BG_PRESSED if pressed else TouchConstants.COL_BG
	var border := TouchConstants.COL_BORDER_PRESSED if pressed else TouchConstants.COL_BORDER
	style.bg_color = Color(bg.r, bg.g, bg.b, bg.a * opacity)
	style.border_color = Color(border.r, border.g, border.b, border.a * opacity)
	style.set_corner_radius_all(maxi(int(rect.size.x * TouchConstants.CORNER_RATIO), 6))
	ci.draw_style_box(style, rect)

	if font == null:
		return
	var text_color := TouchConstants.COL_TEXT_PRESSED if pressed else TouchConstants.COL_TEXT
	text_color.a *= opacity
	var baseline := rect.position.y + rect.size.y * 0.5 + font_size * 0.36
	ci.draw_string(font, Vector2(rect.position.x, baseline), label,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, text_color)


func _get_style() -> StyleBoxFlat:
	if _style == null:
		_style = StyleBoxFlat.new()
		_style.set_border_width_all(TouchConstants.BORDER_WIDTH)
	return _style
