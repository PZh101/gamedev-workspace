class_name CarCenterStack
extends CarPart
## 中控屏总成：屏面本体 + 外框 + 玻璃 + 遮光罩 + 导航条 + 屏幕文字 + 两侧出风口。
##
## 从仪表台里拆出来的理由：它有**自己的坐标系**（按屏幕倾角整体旋转），
## 和台面那种"贴在驾驶舱曲面上"的件放在一起会让两个坐标系互相干扰。
## 拆开后屏幕、出风口、文字天然共面。尺寸读 CarDimensions 的 CONSOLE_* 系列。
## 空调控制面板（旋钮 / 按键）是同一坐标系下的另一件产品，拆在 CarHvacPanel。

# ---------------------------------------------------------------- 字体
## Label3D 不继承 project.godot 的 Control 主题字体，中文字形必须显式指定。
## 这里用 preload 取脚本再调静态方法，而不是写 `AppFont.get_font()`：
## AppFont 是 autoload 单例（同名），在脚本里按类名引用它只在运行期成立，
## 脚本级 load() 会报 "Identifier not found"，连带 CarBody 的解析链一起炸。
## 加 class_name 也解决不了——class_name 与同名 autoload 冲突会被引擎拒绝。
const AppFontScript := preload("res://scripts/AppFont.gd")

# ---------------------------------------------------------------- 屏幕文字
## 屏幕两行文字（主行大字 / 副行小字）。初值是"没接上数据源时的占位"，
## 运行时由 set_screen_text() 覆写（当前风景段的天气）。
var _primary_label: Label3D
var _secondary_label: Label3D

# ---------------------------------------------------------------- 中控台
## 整个中控台挂在一个按屏幕倾角旋转的子节点上，于是"屏幕、出风口、旋钮、文字"
## 天然共面——拼装时最怕的就是这几个件各偏一点，整体就散了。
func _build_ventilation() -> void:
	var stack := Node3D.new()
	stack.name = "CenterStack"
	stack.position = CarDimensions.CONSOLE_SCREEN_CENTER
	stack.rotation.x = deg_to_rad(CarDimensions.CONSOLE_SCREEN_TILT_DEG)
	add_child(stack)

	# --- 面板本体 ---
	# 一整块下探到台面的竖直板：把屏幕、出风口、旋钮统一在一张平面上，
	# 下沿埋进台面，看上去是"从台面长出来的一块"而不是浮在台上的盒子。
	var body := MeshInstance3D.new()
	body.name = "StackBody"
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(
		CarDimensions.CONSOLE_HALF_W * 2.0,
		CarDimensions.CONSOLE_TOP - CarDimensions.CONSOLE_BOTTOM, 0.012)
	body.mesh = body_mesh
	body.material_override = trim_material()
	body.position = Vector3(0.0,
		(CarDimensions.CONSOLE_TOP + CarDimensions.CONSOLE_BOTTOM) * 0.5, -0.008)
	body.layers = CarDimensions.COCKPIT_RENDER_LAYER
	stack.add_child(body)

	# --- 屏幕外框（比玻璃大一圈，形成"边框"）---
	var bezel := MeshInstance3D.new()
	bezel.name = "ScreenBezel"
	var bezel_mesh := BoxMesh.new()
	bezel_mesh.size = Vector3(
		CarDimensions.CONSOLE_SCREEN_SIZE.x + 0.018,
		CarDimensions.CONSOLE_SCREEN_SIZE.y + 0.018, 0.008)
	bezel.mesh = bezel_mesh
	bezel.material_override = accent_trim_material()
	bezel.position = Vector3(0.0, 0.0, -0.001)
	bezel.layers = CarDimensions.COCKPIT_RENDER_LAYER
	stack.add_child(bezel)

	# --- 屏幕玻璃 ---
	var screen := MeshInstance3D.new()
	screen.name = "CenterScreen"
	var screen_mesh := BoxMesh.new()
	screen_mesh.size = Vector3(CarDimensions.CONSOLE_SCREEN_SIZE.x,
		CarDimensions.CONSOLE_SCREEN_SIZE.y, 0.004)
	screen.mesh = screen_mesh
	screen.material_override = screen_material()
	screen.position = Vector3(0.0, 0.0, 0.003)
	screen.layers = CarDimensions.COCKPIT_RENDER_LAYER
	stack.add_child(screen)

	# --- 遮光罩：真车中控屏上沿都有一道遮阳檐，缺了它强光下就是一块反光白板。
	var hood := MeshInstance3D.new()
	hood.name = "ScreenHood"
	var hood_mesh := BoxMesh.new()
	hood_mesh.size = Vector3(CarDimensions.CONSOLE_SCREEN_SIZE.x + 0.018, 0.008, 0.030)
	hood.mesh = hood_mesh
	hood.material_override = trim_material()
	hood.position = Vector3(0.0, CarDimensions.CONSOLE_SCREEN_SIZE.y * 0.5 + 0.012, 0.012)
	hood.layers = CarDimensions.COCKPIT_RENDER_LAYER
	stack.add_child(hood)

	# --- 导航条 ---
	var nav := MeshInstance3D.new()
	nav.name = "CenterNavBar"
	var nav_mesh := BoxMesh.new()
	nav_mesh.size = Vector3(CarDimensions.CONSOLE_SCREEN_SIZE.x - 0.012, 0.018, 0.002)
	nav.mesh = nav_mesh
	nav.material_override = screen_ui_material()
	nav.position = Vector3(0.0, CarDimensions.CONSOLE_SCREEN_SIZE.y * 0.5 - 0.017, 0.0062)
	nav.layers = CarDimensions.COCKPIT_RENDER_LAYER
	stack.add_child(nav)

	_build_screen_text(stack)
	_build_central_vents(stack)

## 屏幕文字：字号按"驾驶视角能读"来定——0.75mm/像素 太小，一屏 10 个汉字会挤成
## 一条灰带；放到 ~1mm/像素、行高 40mm，屏幕上的字才有存在感。
func _build_screen_text(stack: Node3D) -> void:
	for entry: Array in [
		["直行导航", 0.020, 42, 0.00105, CarPart.INTERIOR_SCREEN_TEXT_COLOR],
		["2.4km 出口", -0.030, 30, 0.00078, CarPart.INTERIOR_SCREEN_TEXT_COLOR],
	]:
		var lbl := Label3D.new()
		lbl.name = "ScreenText"
		lbl.text = entry[0]
		lbl.font_size = entry[2]
		lbl.pixel_size = entry[3]
		lbl.modulate = entry[4]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.0, 0.02, 0.04, 0.85)
		lbl.position = Vector3(0.0, entry[1], 0.0080)
		lbl.layers = CarDimensions.COCKPIT_RENDER_LAYER
		var fnt := AppFontScript.get_font()
		if fnt != null:
			lbl.font = fnt
		stack.add_child(lbl)
		if _primary_label == null:
			_primary_label = lbl
		else:
			_secondary_label = lbl

## 车机屏两行文案（主行 / 副行）。空串表示"这一行保持原样"，
## 于是数据源没就绪时屏幕上仍是占位的导航文案。
## 内容来源在逻辑层（当前风景段的天气），本组件只负责显示。
func set_screen_text(primary: String, secondary: String) -> void:
	if _primary_label != null and not primary.is_empty() \
			and _primary_label.text != primary:
		_primary_label.text = primary
	if _secondary_label != null and not secondary.is_empty() \
			and _secondary_label.text != secondary:
		_secondary_label.text = secondary

## 屏幕两侧的中央出风口
func _build_central_vents(stack: Node3D) -> void:
	for i in range(CarDimensions.CONSOLE_VENT_US.size()):
		_build_vent(stack, "CenterVent%d" % i,
			Vector3(CarDimensions.CONSOLE_VENT_US[i], 0.0, 0.0),
			CarDimensions.CONSOLE_VENT_HALF_W, CarDimensions.CONSOLE_VENT_HALF_H)

## 出一个出风口：外框 + 内陷槽 + 横向导流片 + 中央调节环。
## 只有"几个球"是占位符；真车出风口有四层——外圈亮饰条 → 黑洞一样的槽 →
## 槽里的导流片 → 中央拇指可拨的调节环，四层齐了才有"通风口"的说服力。
func _build_vent(parent: Node3D, node_name: String, center: Vector3, half_w: float, half_h: float) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = center
	parent.add_child(root)

	# 外框四根：亮饰条材质，把出风口从面板里"框"出来
	var bar_w := 0.007
	var bar_d := 0.010
	var specs := [
		[Vector3(-half_w, 0.0, 0.0), Vector3(bar_w, half_h * 2.0, bar_d)],
		[Vector3(half_w, 0.0, 0.0), Vector3(bar_w, half_h * 2.0, bar_d)],
		[Vector3(0.0, -half_h, 0.0), Vector3(half_w * 2.0, bar_w, bar_d)],
		[Vector3(0.0, half_h, 0.0), Vector3(half_w * 2.0, bar_w, bar_d)],
	]
	for i in range(specs.size()):
		var bar := MeshInstance3D.new()
		bar.name = "VentFrame%d" % i
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = specs[i][1]
		bar.mesh = bar_mesh
		bar.material_override = vent_bezel_material()
		bar.position = specs[i][0] + Vector3(0.0, 0.0, 0.002)
		bar.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(bar)

	# 内陷槽：越黑越好，让导流片有对比
	var slot := MeshInstance3D.new()
	slot.name = "VentSlot"
	var slot_mesh := BoxMesh.new()
	slot_mesh.size = Vector3(half_w * 2.0 - 0.010, half_h * 2.0 - 0.010, 0.020)
	slot.mesh = slot_mesh
	slot.material_override = vent_slot_material()
	slot.position = Vector3(0.0, 0.0, -0.012)
	slot.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(slot)

	# 横向导流片
	for i in range(3):
		var louver := MeshInstance3D.new()
		louver.name = "VentLouver%d" % i
		var louver_mesh := BoxMesh.new()
		louver_mesh.size = Vector3(half_w * 2.0 - 0.016, 0.005, 0.024)
		louver.mesh = louver_mesh
		louver.material_override = vent_louver_material()
		var t := (float(i) + 0.5) / 3.0
		louver.position = Vector3(0.0, lerpf(-half_h * 0.62, half_h * 0.62, t), -0.004)
		louver.rotation.x = deg_to_rad(-16.0)
		louver.layers = CarDimensions.COCKPIT_RENDER_LAYER
		root.add_child(louver)

	# 中央调节环：拇指可拨的小滚轮
	var ring := MeshInstance3D.new()
	ring.name = "VentAdjuster"
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.009
	ring_mesh.bottom_radius = 0.009
	ring_mesh.height = 0.008
	ring.mesh = ring_mesh
	ring.material_override = knob_material()
	ring.position = Vector3(0.0, 0.0, -0.002)
	ring.rotation.x = deg_to_rad(90.0)
	ring.layers = CarDimensions.COCKPIT_RENDER_LAYER
	root.add_child(ring)

## 由 CarBody 调用：装配本部件。
func build(scale: float = 1.0) -> void:
	_build_ventilation()
