extends Control
## 主菜单控制器：页面状态机（首页 / 关卡选择 / 排名 / 帮助 / 设置）与退出确认弹窗。
## 样式统一来自 MenuUI，背景为动态夜景公路 shader（MenuBackground）。
## Esc 键作为"返回上一级"的全局导航：弹窗 > 二级页 > 首页触发退出确认。

enum Page { HOME, LEVELS, RANKING, HELP, SETTINGS, DRIVING }

const MAIN_SCENE := "res://scenes/Main.tscn"
const VERSION_TEXT := "公路驾驶 v0.5.1"
const HINT_TEXT := "↑ ↓ 选择　Enter 确认　Esc 返回"
const HINT_TEXT_TOUCH := "点按选择　返回键返回"

var _pages := {}
var _current_page: Control
var _start_btn: Button
var _quit_overlay: Control

func _ready() -> void:
	MenuUI.apply_theme(self)
	_add_background()
	_build_home_page()
	var levels_page := _attach_page(LevelsPage.new())
	var ranking_page := _attach_page(RankingPage.new())
	var help_page := _attach_page(HelpPage.new())
	var settings_page := _attach_page(SettingsPage.new())
	var driving_page := _attach_page(DrivingSettingsPage.new())
	_pages[Page.HOME] = _home_root
	_pages[Page.LEVELS] = levels_page
	_pages[Page.RANKING] = ranking_page
	_pages[Page.HELP] = help_page
	_pages[Page.SETTINGS] = settings_page
	_pages[Page.DRIVING] = driving_page
	levels_page.level_selected.connect(_on_level_selected)
	levels_page.back_requested.connect(_go_home)
	ranking_page.back_requested.connect(_go_home)
	help_page.back_requested.connect(_go_home)
	settings_page.back_requested.connect(_go_home)
	driving_page.close_requested.connect(_go_home)
	_show_page(Page.HOME, true)

	# 调试用截图工具：godot --path . -- --menu-shot 后自动截取各级页面并退出
	if OS.get_cmdline_user_args().has("--menu-shot"):
		_capture_debug_shots()
	# 自动化验收入口：--auto-start [index] 从主菜单真实走一遍
	# 「开始游戏 → 选择关卡 → 进入驾驶」，与真人点击同一条代码路径。
	if _auto_start_index() >= 0:
		_run_auto_start(_auto_start_index())

# ---------------------------------------------------------------- 背景与页面

var _home_root: Control

func _add_background() -> void:
	var bg := MenuBackground.new()
	bg.name = "MenuBackground"
	add_child(bg)

func _attach_page(page: Control) -> Control:
	page.visible = false
	add_child(page)
	return page

func _show_page(page: int, animate := true) -> void:
	for key: int in _pages:
		_pages[key].visible = key == page
	_current_page = _pages[page]
	if animate:
		MenuUI.fade_in(_current_page)
	if page == Page.HOME and _start_btn != null:
		_start_btn.grab_focus()
	elif _current_page.has_method("focus_first"):
		_current_page.call("focus_first")

func _go_home() -> void:
	_show_page(Page.HOME)

# ---------------------------------------------------------------- 首页

func _build_home_page() -> void:
	_home_root = Control.new()
	_home_root.name = "HomePage"
	_home_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_home_root)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	content.anchor_left = 0.10
	content.anchor_right = 0.48
	content.anchor_top = 0.15
	content.anchor_bottom = 0.94
	_home_root.add_child(content)

	var title := MenuUI.style_label(Label.new(), 84)
	title.text = "公路驾驶"
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	content.add_child(title)

	var subtitle := MenuUI.style_label(Label.new(), 22, MenuUI.COL_ACCENT_DIM)
	subtitle.text = "HIGHWAY DRIVE"
	content.add_child(subtitle)

	var tagline := MenuUI.style_label(Label.new(), 19, MenuUI.COL_TEXT_DIM)
	tagline.text = "第一视角 · 无尽公路 · 九段风景"
	content.add_child(tagline)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 26.0)
	content.add_child(spacer)

	var menu_box := VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 14)
	content.add_child(menu_box)

	_start_btn = _make_home_button(menu_box, "开始游戏", 26, 60.0, true)
	_start_btn.pressed.connect(func() -> void: _show_page(Page.LEVELS))
	var ranking_btn := _make_home_button(menu_box, "排名", 22, 52.0)
	ranking_btn.pressed.connect(func() -> void: _show_page(Page.RANKING))
	var help_btn := _make_home_button(menu_box, "游戏帮助", 22, 52.0)
	help_btn.pressed.connect(func() -> void: _show_page(Page.HELP))
	var settings_btn := _make_home_button(menu_box, "游戏设置", 22, 52.0)
	settings_btn.pressed.connect(func() -> void: _show_page(Page.SETTINGS))
	var driving_btn := _make_home_button(menu_box, "驾驶设置", 22, 52.0)
	driving_btn.pressed.connect(func() -> void: _show_page(Page.DRIVING))
	var quit_btn := _make_home_button(menu_box, "退出游戏", 22, 52.0)
	quit_btn.pressed.connect(_open_quit_confirm)

	# 底部信息：版本（左）与键位提示（右）
	var version := MenuUI.style_label(Label.new(), 16, Color(0.45, 0.52, 0.62))
	version.text = VERSION_TEXT
	version.anchor_left = 0.02
	version.anchor_top = 0.96
	version.anchor_right = 0.4
	_home_root.add_child(version)

	var hint := MenuUI.style_label(Label.new(), 16, Color(0.45, 0.52, 0.62))
	hint.text = HINT_TEXT_TOUCH if TouchControls.should_enable() else HINT_TEXT
	hint.anchor_left = 0.55
	hint.anchor_right = 0.98
	hint.anchor_top = 0.96
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_home_root.add_child(hint)

func _make_home_button(parent: Container, text: String, font_size: int,
		height: float, primary := false) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(340.0, height)
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuUI.style_button(btn, font_size, primary)
	parent.add_child(btn)
	return btn

# ---------------------------------------------------------------- 退出确认

func _open_quit_confirm() -> void:
	if _quit_overlay != null:
		return
	_quit_overlay = Control.new()
	_quit_overlay.name = "QuitConfirm"
	_quit_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_quit_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_close_quit_confirm())
	_quit_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuUI.panel_style())
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	panel.add_child(vbox)

	var title := MenuUI.style_label(Label.new(), 30)
	title.text = "确定要退出游戏吗？"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := MenuUI.style_label(Label.new(), 18, MenuUI.COL_TEXT_DIM)
	subtitle.text = "未完成的行程不会保存"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(row)

	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.custom_minimum_size = Vector2(180.0, 50.0)
	MenuUI.style_button(cancel_btn, 22)
	cancel_btn.pressed.connect(_close_quit_confirm)
	row.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "退出游戏"
	confirm_btn.custom_minimum_size = Vector2(180.0, 50.0)
	MenuUI.style_button(confirm_btn, 22, true)
	confirm_btn.pressed.connect(func() -> void: get_tree().quit())
	row.add_child(confirm_btn)

	cancel_btn.grab_focus()
	MenuUI.fade_in(panel, 10.0, 0.18)

func _close_quit_confirm() -> void:
	if _quit_overlay != null:
		_quit_overlay.queue_free()
		_quit_overlay = null
		if _current_page == _pages[Page.HOME] and _start_btn != null:
			_start_btn.grab_focus()

# ---------------------------------------------------------------- 输入与流程

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_back()

## Android 返回键：二级页逐级返回，首页弹退出确认（不再直接退出 App）。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()

func _handle_back() -> void:
	if _pages.is_empty():
		return
	if _quit_overlay != null:
		_close_quit_confirm()
	elif _current_page == _pages[Page.HOME]:
		_open_quit_confirm()
	else:
		_go_home()

func _on_level_selected(level: Dictionary) -> void:
	LevelManager.start_level(level)
	get_tree().change_scene_to_file(MAIN_SCENE)

# ---------------------------------------------------------------- 自动化入口
## 解析 --auto-start [index]：返回要选的关卡卡片序号；未指定时返回 -1。
func _auto_start_index() -> int:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		var a := str(args[i])
		if a == "--auto-start":
			if i + 1 < args.size() and str(args[i + 1]).is_valid_int():
				return int(args[i + 1])
			return 0
		if a.begins_with("--auto-start="):
			var v := a.substr(12)
			if v.is_valid_int():
				return int(v)
			return 0
	return -1

## 自动化验收：走完「开始游戏 → 关卡选择 → 选中关卡」这条真实玩家路径。
## 刻意使用按钮自身的 pressed 信号，而不是直接调用内部方法，
## 这样自动化跑的就是玩家会跑的那条代码路径。
func _run_auto_start(card_index: int) -> void:
	await get_tree().process_frame
	# 留证：主菜单首页截图，供验收脚本确认确实从主菜单出发
	await _save_auto_shot("auto_menu_home")
	# 1) 点"开始游戏"进入关卡选择页
	_start_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	# 留证：关卡选择页截图，供验收脚本确认确实经过了选图这一步
	await _save_auto_shot("auto_menu_levels")
	# 2) 在关卡选择页点第 N 张卡片
	var levels_page := _pages[Page.LEVELS] as LevelsPage
	if levels_page == null:
		push_error("AutoStart: 找不到关卡选择页")
		get_tree().quit(1)
		return
	levels_page.press_card(card_index)

## 自动化流程留证截图
func _save_auto_shot(shot_name: String) -> void:
	var dir := ProjectSettings.globalize_path("res://_shots")
	DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [dir, shot_name])

## 调试截图：依次展示各页面并保存到 res://_shots/（仅 --menu-shot 参数时启用）
func _capture_debug_shots() -> void:
	var dir := ProjectSettings.globalize_path("res://_shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var pages := {
		"menu_home": Page.HOME,
		"menu_levels": Page.LEVELS,
		"menu_ranking": Page.RANKING,
		"menu_help": Page.HELP,
		"menu_settings": Page.SETTINGS,
	}
	for shot_name: String in pages:
		_show_page(pages[shot_name], false)
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [dir, shot_name])
	get_tree().quit()
