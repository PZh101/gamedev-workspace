class_name CarPart
extends Node3D
## 车身部件基类。
##
## 所有车身组件（外壳 / 温室 / 玻璃 / 车轮 / 灯具 / 内饰 / 仪表台 / 细节）
## 都继承本类，统一约定：
##   · `build()` 是唯一的装配入口，由 CarBody 按固定顺序调用；
##   · 组件自己创建 MeshInstance3D 并挂在自己身上，不碰父节点——
##     这条规矩避免了 Godot "Parent node is busy setting up children" 的坑；
##   · 所有尺寸一律从 CarDimensions 读，组件内部不写死数值。
##
## 这样"改一个尺寸 → 只动 CarDimensions"、"换一种车型 → 只换组件"，
## 而不必在一个上千行的文件里翻找。
##
## ## 内饰材质库
## 内饰件的颜色与表面属性集中定义在这里（见下方 `INTERIOR_*` 常量与
## `*_material()` 工厂函数），而不是散落在各个组件里。
## 原因很实际：内饰是一个整体，仪表台软包、门板、座椅、地毯之间
## 存在"同一套内饰"的视觉关系，颜色一旦散落，调一次内饰色要翻五个文件，
## 而且很容易出现"门板比仪表台亮一级"这种没有设计依据的随机差异。

## 由 CarBody 调用，构造本部件的全部几何
func build(_scale: float = 1.0) -> void:
	# 注意：Godot 4.2 的 Script 没有 get_global_name()，
	# 这里用 resource_path（脚本路径）标识未实现的部件。
	push_error("%s 未实现 build()" % get_script().resource_path)

## 快速创建一个带材质的 MeshInstance3D 子节点
func _mesh(name: String, mesh: Mesh, mat: StandardMaterial3D, layers: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.layers = layers
	add_child(mi)
	return mi

## 车漆材质：外壳、温室、轮眉共用同一份，
## 这样"翼子板 / 车顶 / 轮眉"看上去是同一块钣金，而不是三种颜色的零件拼起来。
static func paint_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.11, 0.10)
	m.roughness = 0.30
	m.metallic = 0.30
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## 内饰哑光软包：仪表台台面 / 门板 / 座椅包覆共用。
##
## 关键：仪表台内饰**绝不能**用车身漆色。真车台面永远是深炭灰软包，
## 视线正前方糊着一大片车身红漆，座舱立刻退回"散装模型"的状态。
static func soft_trim_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.105, 0.110, 0.122)
	m.roughness = 0.92
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## 内饰缎面饰条 / 出风口导流片 / 旋钮：与软包同色系但更亮、更反光，
## 用来在软包上分出"这一条是饰条、那一块是布面"的层次。
static func accent_trim_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.30, 0.31, 0.335)
	m.roughness = 0.34
	m.metallic = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## 内饰硬塑：仪表罩座 / 出风口壳体 / 中控台体。
## 比软包更黑更哑，让"罩体"从"布面"里立起来。
static func hard_trim_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.035, 0.037, 0.042)
	m.roughness = 0.72
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## 扬声器网罩等网面材质：更暗、更哑，压住高光。
static func grille_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.045, 0.047, 0.052)
	m.roughness = 0.86
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# ---------------------------------------------------------------- 内饰材质库
# 约定：
#   · 所有深色内饰件 metallic = 0 —— Godot 默认 metallic 为 0，
#     但如果沿用车漆那种"半金属"设置，塑料件在阳光下会泛出金属高光，
#     看起来像镀铬件而不是内饰；
#   · 深色内饰 roughness 落在 0.78~0.98 —— 皮革/软包一律接近全漫反射，
#     这是"车内像产品"与"车内像塑料玩具"最直接的区别；
#   · 只有饰条、旋钮刻度环这类小面积金属件才给 metallic。

## 内饰基色（仪表台主体 / 立柱 / 中控台本体）：炭灰，不是纯黑
##
## 为什么不是纯黑：纯黑内饰在有光照的画面里会塌成一块"黑洞"，
## 所有做出来的细节（分缝、导流片、饰条）全部被吞掉，
## 座舱就退回"灰黑几何体"。深炭灰同样压得住，但**亮部还留得住层次**。
const INTERIOR_TRIM_COLOR := Color(0.168, 0.174, 0.188)
const INTERIOR_TRIM_ROUGH := 0.88

## 仪表台上表面软包：比下段硬塑更深、更哑，形成"上软下硬"的两段关系
const INTERIOR_PAD_COLOR := Color(0.118, 0.116, 0.114)
const INTERIOR_PAD_ROUGH := 0.96

## 门板 / 台面侧饰板：比仪表台基色浅一档的深灰，让车门不与仪表台糊在一起
const INTERIOR_PANEL_COLOR := Color(0.228, 0.232, 0.242)
const INTERIOR_PANEL_ROUGH := 0.84

## 座椅皮革：略带暖调的中深灰，比门板略深
const INTERIOR_SEAT_COLOR := Color(0.208, 0.198, 0.186)
const INTERIOR_SEAT_ROUGH := 0.80

## 地毯：全内饰最暗最深的一块，用来压住地板、避免大面积反光
const INTERIOR_CARPET_COLOR := Color(0.072, 0.072, 0.078)
const INTERIOR_CARPET_ROUGH := 0.98

## 车顶内衬：浅灰织物，唯一应该偏亮的内饰件（真车顶棚是浅色的）
const INTERIOR_HEADLINER_COLOR := Color(0.340, 0.345, 0.356)
const INTERIOR_HEADLINER_ROUGH := 1.0

## 缝线 / 分缝线：内饰上唯一允许的亮色线，用来"读出"皮革的拼接关系。
## 分缝线本身要比周围**更深**——周围一旦提亮，缝必须压得更黑才读得出是缝。
const INTERIOR_STITCH_COLOR := Color(0.640, 0.615, 0.575)
const INTERIOR_SEAM_COLOR := Color(0.022, 0.022, 0.026)

## 空调控制面板：比旋钮本体暗一档的中深灰。
## 面板比旋钮亮，旋钮就从面板里"化掉"了——旋钮必须比它所处的面更亮才读得出是控件。
const INTERIOR_CONTROL_COLOR := Color(0.098, 0.103, 0.114)

## 旋钮本体 / 旋钮顶面高光
const INTERIOR_KNOB_COLOR := Color(0.215, 0.222, 0.236)
const INTERIOR_KNOB_CAP_COLOR := Color(0.420, 0.430, 0.450)

## 金属饰条 / 刻度环：小面积高光件
const INTERIOR_METAL_COLOR := Color(0.575, 0.590, 0.610)
const INTERIOR_METAL_ROUGH := 0.28

## 出风口：外框 / 槽底 / 导流片三段灰阶
const INTERIOR_VENT_BEZEL_COLOR := Color(0.186, 0.192, 0.204)
const INTERIOR_VENT_SLOT_COLOR := Color(0.012, 0.012, 0.015)
const INTERIOR_VENT_LOUVER_COLOR := Color(0.285, 0.292, 0.306)

## 中控屏玻璃 / 界面 / 文字
const INTERIOR_SCREEN_COLOR := Color(0.030, 0.048, 0.066)
const INTERIOR_SCREEN_UI_COLOR := Color(0.070, 0.360, 0.420)
const INTERIOR_SCREEN_TEXT_COLOR := Color(0.720, 0.940, 0.980)

## 通用哑光材质工厂：内饰件一律走这里，保证 metallic / cull 设置统一
static func matte_material(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## 小面积金属件：刻度环、饰条、扶手拉手
static func metal_material(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = 0.65
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func trim_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_TRIM_COLOR, INTERIOR_TRIM_ROUGH)

static func pad_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_PAD_COLOR, INTERIOR_PAD_ROUGH)

static func panel_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_PANEL_COLOR, INTERIOR_PANEL_ROUGH)

static func seat_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_SEAT_COLOR, INTERIOR_SEAT_ROUGH)

static func carpet_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_CARPET_COLOR, INTERIOR_CARPET_ROUGH)

static func headliner_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_HEADLINER_COLOR, INTERIOR_HEADLINER_ROUGH)

static func stitch_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_STITCH_COLOR, 0.80)

static func seam_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_SEAM_COLOR, 0.95)

static func control_panel_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_CONTROL_COLOR, 0.66)

static func knob_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_KNOB_COLOR, 0.48)

static func knob_cap_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_KNOB_CAP_COLOR, 0.30)

static func metal_trim_material() -> StandardMaterial3D:
	return metal_material(INTERIOR_METAL_COLOR, INTERIOR_METAL_ROUGH)

static func vent_bezel_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_VENT_BEZEL_COLOR, 0.62)

static func vent_slot_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_VENT_SLOT_COLOR, 0.90)

static func vent_louver_material() -> StandardMaterial3D:
	return matte_material(INTERIOR_VENT_LOUVER_COLOR, 0.66)

## 中控屏玻璃：低粗糙度 + 自发光，屏幕在暗车厢里才"亮得起来"
static func screen_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = INTERIOR_SCREEN_COLOR
	m.roughness = 0.10
	m.metallic = 0.0
	m.emission_enabled = true
	m.emission = Color(0.05, 0.13, 0.18)
	m.emission_energy_multiplier = 0.40
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## 屏幕界面色块（导航条 / 按钮）：自发光，不受车内光照影响
static func screen_ui_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = INTERIOR_SCREEN_UI_COLOR
	m.emission_enabled = true
	m.emission = INTERIOR_SCREEN_UI_COLOR
	m.emission_energy_multiplier = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
