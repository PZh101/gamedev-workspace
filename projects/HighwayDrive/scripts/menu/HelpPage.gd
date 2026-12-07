class_name HelpPage
extends Control
## 二级页：游戏帮助。左侧分类导航 + 右侧内容区（RichTextLabel）。

signal back_requested

const ACCENT_HEX := "#ffc94d"
const DIM_HEX := "#9fb0c8"

var _content: RichTextLabel
var _sections: Array = []   # [{title, bbcode}]
var _category_group := ButtonGroup.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_sections()

	var back := _make_back_button()
	back.pressed.connect(func() -> void: back_requested.emit())
	add_child(back)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 布局容器不拦截鼠标，避免遮挡左上角的返回按钮
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuUI.panel_style())
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	var title := MenuUI.style_label(Label.new(), 38)
	title.text = "游戏帮助"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 22)
	hbox.custom_minimum_size = Vector2(860.0, 430.0)
	vbox.add_child(hbox)

	var sidebar := VBoxContainer.new()
	sidebar.add_theme_constant_override("separation", 10)
	hbox.add_child(sidebar)

	_content = RichTextLabel.new()
	_content.bbcode_enabled = true
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_font_size_override("normal_font_size", 20)
	_content.add_theme_font_size_override("bold_font_size", 22)
	_content.add_theme_font_size_override("italics_font_size", 20)
	_content.add_theme_color_override("default_color", MenuUI.COL_TEXT)
	hbox.add_child(_content)

	# 分类按钮（单选）
	var first := true
	for section: Dictionary in _sections:
		var btn := Button.new()
		btn.text = str(section["title"])
		btn.toggle_mode = true
		btn.button_group = _category_group
		btn.custom_minimum_size = Vector2(180.0, 48.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		MenuUI.style_button(btn, 20)
		btn.pressed.connect(_on_category.bind(str(section["title"])))
		sidebar.add_child(btn)
		if first:
			btn.button_pressed = true
			_show_section(0)
			first = false

func focus_first() -> void:
	if _content != null and _content.get_parent() != null:
		var sidebar: Control = _content.get_parent().get_child(0)
		if sidebar.get_child_count() > 0:
			sidebar.get_child(0).grab_focus()

func _on_category(title: String) -> void:
	for i in _sections.size():
		if _sections[i]["title"] == title:
			_show_section(i)
			return

func _show_section(index: int) -> void:
	if _content == null:
		return
	_content.text = str(_sections[index]["bbcode"])
	MenuUI.fade_in(_content, 6.0, 0.18)

func _build_sections() -> void:
	_sections = [
		{"title": "游戏介绍", "bbcode": _intro_text()},
		{"title": "操作方式", "bbcode": _controls_text()},
		{"title": "关卡目标", "bbcode": _goals_text()},
		{"title": "驾驶提示", "bbcode": _tips_text()},
		{"title": "关于", "bbcode": _about_text()},
	]

func _intro_text() -> String:
	return "[b][color=%s]第一视角公路驾驶[/color][/b]\n\n在程序生成的无尽公路上前行，沿路风景按里程逐段变换：[color=%s]草原花海、云杉林海、山乡人家、湖畔湿地、秋色长廊、金色田野、雪岭垯口、丹霞峡谷与古刹山门[/color]。\n\n地面色彩、树林、花田、村舍、湖泊与雪峰会在行驶中依次掠过，屏幕顶部实时显示当前风景名。\n\n公路弯曲起伏，上坡减速、下坡助推；车辆不会自动加速，不给油就靠惯性滑行。" % [ACCENT_HEX, DIM_HEX]

func _controls_text() -> String:
	return "[b][color=%s]操作方式[/color][/b]\n\n[color=%s]W / ↑[/color]　油门（不给油没有动力，靠惯性滑行）\n[color=%s]S / ↓[/color]　刹车（按住减速，可完全刹停；关卡模式停稳后继续按住即倒车，无尽公路不可倒车）\n[color=%s]Space[/color]　驻车制动（拉起后锁死车辆，再按释放）\n[color=%s]← / → 或 A / D[/color]　左右转向（松手自动回正，车速越快转向越沉）\n[color=%s]E[/color]　观景点拍照（停稳在观景台内才生效）\n[color=%s]Esc[/color]　暂停菜单（继续行驶 / 驾驶设置 / 返回主菜单；可在驾驶设置中改绑）\n\n键盘 [color=%s]↑ ↓[/color] 选择菜单项，[color=%s]Enter[/color] 确认，[color=%s]Esc[/color] 返回上一级。" % \
		[ACCENT_HEX, ACCENT_HEX, ACCENT_HEX, ACCENT_HEX, ACCENT_HEX, ACCENT_HEX, ACCENT_HEX, DIM_HEX, DIM_HEX, DIM_HEX]

func _goals_text() -> String:
	var text := "[b][color=%s]关卡目标[/color][/b]\n\n在主菜单选择关卡，行驶里程达到目标即通关：\n" % ACCENT_HEX
	var levels: Array = ConfigManager.get_section("levels", [])
	for level: Dictionary in levels:
		var goal := float(level.get("goal_value", 0.0))
		var goal_text := ("%.0f" % goal) if goal < 10000.0 else ("%.1f万" % (goal / 10000.0))
		text += "[color=%s]·  %s[/color] —— %s（目标 %s%s）\n" % [
			DIM_HEX, str(level.get("name", "")), str(level.get("desc", "")),
			goal_text, str(level.get("unit", ""))]
	text += "\n[color=%s]无尽公路[/color]：无通关目标，也没有油耗、服务区与倒车；唯一机制是车损——贴护栏刮蹭时按车速损失车辆健康，健康归零游戏结束。\n\n关卡定义可在 config/game_config.json 的 levels 段中自由增删修改。" % ACCENT_HEX
	return text

func _tips_text() -> String:
	return "[b][color=%s]驾驶提示[/color][/b]\n\n· 上坡减速、下坡助推，长下坡注意提前刹车\n· 刮蹭护栏会摩擦掉速，贴边行驶需谨慎\n· 弯道处车速过快容易撞上护栏，提前减速\n· 驻车制动（Space）可完全锁死车辆，方便观景\n· 沿路风景逐段变换，留意屏幕顶部的风景名提示\n· 路侧金色信标处是观景台：减速驶离路面开上平台，停稳后按 E 收录风景\n· 关卡模式留意右下油量条：低油转琥珀色，耗尽后动力受限，尽快到服务区停稳加油\n· 中控屏显示下一个服务区与观景点的沿路距离，跟着它开就不会错过\n· 只有观景点与服务区前后护栏会让开，其余路段仍需保持在路面内\n· 关卡模式停稳后继续按住 S/↓ 可以倒车，倒进停车位或从窄处退出，仪表显示 R\n· 无尽公路没有油量和服务区，也不能倒车；贴护栏刮蹭会按车速损失车辆健康\n· 无尽公路右下角是车辆健康条：绿色安全，低转琥珀与红色，归零即结束
· 顺着车道地面箭头的方向行驶就不会走反：右侧两车道指向前方，左侧两车道是来车方向
· 驻车停稳后按住鼠标右键可绕车环视，滚轮缩放；松开右键回到原视角
· 暂停菜单与主菜单都有「驾驶设置」：可调动力、油耗、服务区分布、按键与视角，改动自动保存" % ACCENT_HEX

func _about_text() -> String:
	return "[b][color=%s]关于[/color][/b]\n\n[color=%s]公路驾驶（Highway Drive）[/color]\n第一视角公路旅行原型，采用 Godot 4.2 引擎开发。\n\n所有数值与关卡集中在 config/game_config.json，可自由调整；发动机与刹车参数可在 tuning_shop 段中配置。\n\n当前为占位原型（Greyboxing）：先用几何体验证玩法与手感，美术资源后续替换。" % [ACCENT_HEX, DIM_HEX]

func _make_back_button() -> Button:
	var back := Button.new()
	back.text = "‹  返回"
	back.position = Vector2(28.0, 24.0)
	back.custom_minimum_size = Vector2(120.0, 44.0)
	MenuUI.style_button(back, 20)
	return back
