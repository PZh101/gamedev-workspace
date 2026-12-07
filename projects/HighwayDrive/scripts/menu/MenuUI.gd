class_name MenuUI
extends RefCounted
## 菜单 UI 共享样式库：统一色板与 StyleBox 构建。
## 供主菜单各页面与游戏内暂停/结算弹层复用，保证视觉风格一致。

const COL_TEXT := Color(0.92, 0.94, 0.98)
const COL_TEXT_DIM := Color(0.62, 0.69, 0.80)
const COL_ACCENT := Color(1.0, 0.80, 0.30)
const COL_ACCENT_DIM := Color(1.0, 0.80, 0.30, 0.55)
const COL_PANEL_BG := Color(0.05, 0.08, 0.14, 0.94)
const COL_PANEL_BORDER := Color(1.0, 0.80, 0.30, 0.22)
const COL_BTN_BG := Color(0.10, 0.16, 0.26, 0.88)
const COL_BTN_BG_HOVER := Color(0.15, 0.23, 0.38, 0.94)
const COL_BTN_BG_PRESSED := Color(0.07, 0.11, 0.19, 0.96)
const COL_BTN_PRIMARY := Color(0.96, 0.73, 0.28)
const COL_PRIMARY_TEXT := Color(0.10, 0.13, 0.20)

## 通用扁平样式：背景 + 圆角 + 可选描边与内容边距
static func flat(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 8,
		border_width: int = 0, margin_h: float = 0.0, margin_v: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_width > 0:
		sb.set_border_width_all(border_width)
		sb.border_color = border
	if margin_h > 0.0 or margin_v > 0.0:
		sb.content_margin_left = margin_h
		sb.content_margin_right = margin_h
		sb.content_margin_top = margin_v
		sb.content_margin_bottom = margin_v
	return sb

static func _with_left_bar(sb: StyleBoxFlat, bar_color: Color) -> StyleBoxFlat:
	sb.border_width_left = 4
	sb.border_color = bar_color
	return sb

## 普通按钮样式
static func button_styles() -> Dictionary:
	return {
		"normal": flat(COL_BTN_BG, Color(1, 1, 1, 0.10), 8, 1, 26.0, 12.0),
		"hover": flat(COL_BTN_BG_HOVER, COL_ACCENT_DIM, 8, 1, 26.0, 12.0),
		"pressed": flat(COL_BTN_BG_PRESSED, COL_ACCENT_DIM, 8, 1, 26.0, 12.0),
		"focus": flat(COL_BTN_BG_HOVER, COL_ACCENT, 8, 2, 26.0, 12.0),
		"disabled": flat(Color(0.08, 0.10, 0.15, 0.6), Color(1, 1, 1, 0.05), 8, 1, 26.0, 12.0),
	}

## 主行动按钮样式（琥珀底、深色字）
static func primary_button_styles() -> Dictionary:
	return {
		"normal": flat(COL_BTN_PRIMARY, Color(1, 1, 1, 0.25), 8, 1, 26.0, 12.0),
		"hover": flat(Color(1.0, 0.80, 0.38), Color(1, 1, 1, 0.40), 8, 1, 26.0, 12.0),
		"pressed": flat(Color(0.82, 0.60, 0.20), COL_ACCENT, 8, 1, 26.0, 12.0),
		"focus": flat(Color(1.0, 0.80, 0.38), Color(1, 1, 1, 0.90), 8, 2, 26.0, 12.0),
		"disabled": flat(Color(0.5, 0.42, 0.25, 0.6), Color(1, 1, 1, 0.10), 8, 1, 26.0, 12.0),
	}

## 关卡卡片样式（左侧色条 + 悬停描边）
static func card_styles() -> Dictionary:
	var normal := _with_left_bar(
		flat(Color(0.06, 0.10, 0.17, 0.90), Color(1, 1, 1, 0.08), 10, 1), Color(1, 1, 1, 0.18))
	_card_margins(normal)
	var hover := _with_left_bar(
		flat(COL_BTN_BG_HOVER, Color(1, 1, 1, 0.10), 10, 1), COL_ACCENT)
	_card_margins(hover)
	var pressed := _with_left_bar(
		flat(COL_BTN_BG_PRESSED, Color(1, 1, 1, 0.10), 10, 1), COL_ACCENT)
	_card_margins(pressed)
	var focus := _with_left_bar(
		flat(COL_BTN_BG_HOVER, COL_ACCENT, 10, 2), COL_ACCENT)
	_card_margins(focus)
	return {"normal": normal, "hover": hover, "pressed": pressed, "focus": focus}

static func _card_margins(sb: StyleBoxFlat) -> void:
	sb.content_margin_left = 30.0
	sb.content_margin_right = 26.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0

## 弹层面板样式
static func panel_style() -> StyleBoxFlat:
	return flat(COL_PANEL_BG, COL_PANEL_BORDER, 14, 1, 48.0, 36.0)

## 统一按钮外观：样式盒 + 字号 + 字色，并允许键盘聚焦；
## 同时在此一处挂全局 UI 音效（点击 / 悬停），主菜单与游戏内弹层按钮都走这里。
static func style_button(btn: Button, font_size: int = 22, primary := false) -> Button:
	var styles: Dictionary = primary_button_styles() if primary else button_styles()
	for key: String in styles:
		btn.add_theme_stylebox_override(key, styles[key])
	btn.add_theme_font_size_override("font_size", font_size)
	btn.pressed.connect(func() -> void: AudioManager.play_ui("click"))
	if primary:
		for key in ["font_color", "font_hover_color", "font_pressed_color",
				"font_focus_color", "font_hover_pressed_color"]:
			btn.add_theme_color_override(key, COL_PRIMARY_TEXT)
	else:
		btn.add_theme_color_override("font_color", COL_TEXT)
		btn.add_theme_color_override("font_hover_color", COL_ACCENT)
		btn.add_theme_color_override("font_focus_color", COL_ACCENT)
		btn.add_theme_color_override("font_pressed_color", COL_TEXT_DIM)
	btn.focus_mode = Control.FOCUS_ALL
	return btn

static func style_label(label: Label, font_size: int, color: Color = COL_TEXT,
		outline_size: int = 0) -> Label:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if outline_size > 0:
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("outline_size", outline_size)
	return label

## 为整棵 UI 树注入默认主题（按钮/弹窗菜单），节点级 override 优先
static func apply_theme(root: Control) -> Theme:
	var t := Theme.new()
	t.set_stylebox("normal", "Button", button_styles()["normal"])
	t.set_stylebox("hover", "Button", button_styles()["hover"])
	t.set_stylebox("pressed", "Button", button_styles()["pressed"])
	t.set_stylebox("focus", "Button", button_styles()["focus"])
	t.set_stylebox("disabled", "Button", button_styles()["disabled"])
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", COL_ACCENT)
	t.set_color("font_focus_color", "Button", COL_ACCENT)
	t.set_font_size("font_size", "Button", 22)
	for key in ["normal", "hover", "pressed", "focus", "disabled"]:
		t.set_stylebox(key, "OptionButton", button_styles()[key])
	t.set_color("font_color", "OptionButton", COL_TEXT)
	t.set_stylebox("panel", "PopupMenu", flat(Color(0.07, 0.11, 0.18, 0.98), COL_PANEL_BORDER, 8, 1, 6.0, 6.0))
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", COL_ACCENT)
	t.set_stylebox("hover", "PopupMenu", flat(COL_BTN_BG_HOVER, Color(0, 0, 0, 0), 6, 0, 10.0, 4.0))
	root.theme = t
	return t

## 页面进场动画：淡入 + 轻微上移（Tween 驱动）
static func fade_in(ctrl: Control, slide := 16.0, duration := 0.26) -> void:
	ctrl.modulate.a = 0.0
	var base_y := ctrl.position.y
	ctrl.position.y = base_y + slide
	var tw := ctrl.create_tween().set_parallel(true)
	tw.tween_property(ctrl, "modulate:a", 1.0, duration)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "position:y", base_y, duration)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
