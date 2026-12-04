extends Control
## 主菜单：关卡选择（关卡定义来自 config/game_config.json 的 levels 段）。
## 选中关卡后写入 LevelManager，再切换到 Main 场景。

const MAIN_SCENE := "res://scenes/Main.tscn"

var _help_layer: CanvasLayer

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.14, 0.21)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title := Label.new()
	title.text = "公路驾驶"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "—— 选择关卡 ——"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 26)
	subtitle.add_theme_color_override("font_color", Color(0.72, 0.78, 0.85))
	vbox.add_child(subtitle)

	var levels: Array = ConfigManager.get_section("levels", [])
	if levels.is_empty():
		push_warning("MainMenu: 配置中未找到 levels 段，仅提供自由驾驶")
	for level: Dictionary in levels:
		var goal_value := float(level.get("goal_value", 0.0))
		var btn := Button.new()
		btn.text = "%s\n%s（目标 %s%s）" % [
			str(level.get("name", "未命名")),
			str(level.get("desc", "")),
			_fmt_goal(goal_value), str(level.get("unit", "")),
		]
		btn.custom_minimum_size = Vector2(520.0, 88.0)
		btn.add_theme_font_size_override("font_size", 26)
		btn.pressed.connect(_on_level_selected.bind(level))
		vbox.add_child(btn)

	var free_btn := Button.new()
	free_btn.text = "自由驾驶（无通关目标）"
	free_btn.custom_minimum_size = Vector2(520.0, 60.0)
	free_btn.add_theme_font_size_override("font_size", 22)
	free_btn.pressed.connect(_on_level_selected.bind({}))
	vbox.add_child(free_btn)

	var help_btn := Button.new()
	help_btn.text = "游戏帮助"
	help_btn.custom_minimum_size = Vector2(520.0, 60.0)
	help_btn.add_theme_font_size_override("font_size", 22)
	help_btn.pressed.connect(_show_help)
	vbox.add_child(help_btn)

	var quit_btn := Button.new()
	quit_btn.text = "退出游戏"
	quit_btn.custom_minimum_size = Vector2(520.0, 60.0)
	quit_btn.add_theme_font_size_override("font_size", 22)
	quit_btn.pressed.connect(func() -> void: get_tree().quit())
	vbox.add_child(quit_btn)

	_help_layer = null

func _show_help() -> void:
	if _help_layer != null:
		return
	_help_layer = CanvasLayer.new()
	add_child(_help_layer)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_close_help())
	_help_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help_layer.add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "游戏帮助"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640.0, 420.0)
	vbox.add_child(scroll)

	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.custom_minimum_size = Vector2(600.0, 0.0)
	body.add_theme_font_size_override("normal_font_size", 22)
	body.add_theme_font_size_override("bold_font_size", 24)
	body.text = "[b]【游戏介绍】[/b]\n第一视角公路驾驶游戏：在程序生成的公路上无尽前行，沿路风景按里程逐段变换——草原花海、云杉林海、山乡人家、湖畔湿地、秋色长廊、金色田野、雪岭垭口、丹霞峡谷与古刹山门；地面色彩、树林、花田、村舍、湖泊与雪峰都会在行驶中依次掠过，屏幕顶部显示当前风景名。\n\n[b]【操作方式】[/b]\nW / ↑：油门（不给油就没有动力，车辆靠惯性滑行）\nS / ↓：刹车（按住减速，可完全刹停）\nSpace：驻车制动（拉起后锁死车辆，再按释放）\n← / → 或 A / D：左右转向（松手自动回正，车速越快转向越沉）\nEsc：暂停菜单（继续行驶 / 返回主菜单）\n\n[b]【关卡目标】[/b]\n在主菜单选择关卡，行驶里程达到目标即通关：\n· 唐僧取经路——十万八千里，功德圆满\n· 国道 G318——5476 公里，山路多弯多坡\n· 也可选“自由驾驶”，无目标闲逛\n\n[b]【驾驶提示】[/b]\n· 上坡减速、下坡助推，长下坡注意提前刹车\n· 刮蹭护栏会摩擦掉速，贴边行驶需谨慎\n· 弯道处车速过快容易撞上护栏，提前减速\n\n[b]【其他】[/b]\n关卡定义可在 config/game_config.json 的 levels 段中自由增删修改；发动机与刹车参数可在 tuning_shop 段中配置。"
	scroll.add_child(body)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(320.0, 52.0)
	close_btn.add_theme_font_size_override("font_size", 24)
	close_btn.pressed.connect(_close_help)
	vbox.add_child(close_btn)

func _close_help() -> void:
	if _help_layer != null:
		_help_layer.queue_free()
		_help_layer = null

func _on_level_selected(level: Dictionary) -> void:
	LevelManager.start_level(level)
	get_tree().change_scene_to_file(MAIN_SCENE)

func _fmt_goal(v: float) -> String:
	if v < 10000.0:
		return "%.0f" % v
	return "%.1f万" % (v / 10000.0)
