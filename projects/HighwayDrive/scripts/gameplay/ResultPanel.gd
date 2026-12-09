class_name ResultPanel
extends RefCounted
## 结算内容构建：把 RunSettlement.finalize() 的结果字典变成可显示的控件。
##
## 只做表现，不参与计算，也不读写存储——数据全部来自传入的字典。

const COLOR_TITLE := Color(1.0, 0.85, 0.45)
const COLOR_TEXT := Color(0.92, 0.94, 0.97)
const COLOR_MUTED := Color(0.72, 0.78, 0.85)
const COLOR_COIN := Color(1.0, 0.86, 0.40)
const COLOR_RECORD := Color(0.55, 0.95, 0.62)
const MAX_STARS := 3

## 返回一个可直接塞进结算弹层的 VBoxContainer
static func build(result: Dictionary) -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)

	var stars := clampi(int(result.get("stars", 0)), 0, MAX_STARS)
	_add_line(vbox, "评级 %s  （%d/%d 星）" % [
		"★".repeat(stars) + "☆".repeat(MAX_STARS - stars), stars, MAX_STARS], 30, COLOR_TITLE)

	var parts: Dictionary = result.get("parts", {}) if result.get("parts", {}) is Dictionary else {}
	_add_line(vbox, "里程 %d%%  ·  用时 %d%%  ·  驾驶 %d%%" % [
		_percent(parts.get("distance", 0.0)),
		_percent(parts.get("time", 0.0)),
		_percent(parts.get("clean", 0.0)),
	], 22, COLOR_TEXT)

	_add_line(vbox, "平均车速 %.0f km/h  ·  用时 %s  ·  刮蹭 %d 次  ·  撞车 %d 次  ·  收录观景点 %d" % [
		float(result.get("avg_speed", 0.0)) * 3.6,
		_format_time(float(result.get("elapsed", 0.0))),
		int(result.get("scrapes", 0)),
		int(result.get("collisions", 0)),
		int(result.get("captures", 0)),
	], 20, COLOR_MUTED)

	_add_line(vbox, "获得金币 +%d（余额 %d）" % [
		int(result.get("coins_earned", 0)),
		int(result.get("coins_balance", 0)),
	], 24, COLOR_COIN)

	var flags: Array = []
	if bool(result.get("new_stars", false)):
		flags.append("星级")
	if bool(result.get("new_time", false)):
		flags.append("用时")
	if bool(result.get("new_speed", false)):
		flags.append("平均车速")
	if not flags.is_empty():
		_add_line(vbox, "新纪录：%s" % "、".join(flags), 20, COLOR_RECORD)

	return vbox

static func _percent(value: Variant) -> int:
	if value is float or value is int:
		return int(round(clampf(float(value), 0.0, 1.0) * 100.0))
	return 0

static func _format_time(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	return "%d:%02d" % [total / 60, total % 60]

static func _add_line(parent: Control, text: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
