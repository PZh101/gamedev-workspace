class_name CarBody
extends Node3D
## 整车装配器（**只做装配，不含几何**）。
##
## ## 建模思路（与早期版本的关键区别）
## 先造一台**完整、紧凑的汽车**，再把相机放进驾驶位。
##
## ## 为什么拆成组件
## 早期版本把这个文件写成 1200+ 行，把外壳、温室、玻璃、车轮、灯具、内饰、
## 细节全部堆在一起。结果是：改一处缩进就会让整车消失，任何尺寸调整都要
## 在千行文件里翻找。拆分后：
##   · 尺寸只写在 `CarDimensions` 一处；
##   · 网格工具只写在 `SurfaceBuilder` 一处；
##   · 每个几何部件是一个独立组件（`CarPart` 子类），互不干扰；
##   · 本文件只剩"按什么顺序装配哪些组件"这一件事。
##
## ## 组件清单
##   CarShell       车身外壳（引擎盖 / 翼子板 / 车门 / 后备箱连续蒙皮）
##   CarGreenhouse  温室框架（车顶 / 立柱 / 边梁）
##   CarGlazing     玻璃（风挡 / 侧窗 / 后窗）
##   CarWheels      四个车轮
##   CarLighting    灯具 / 格栅 / 保险杠
##   CarInterior    内饰（内衬 / 立柱 / 门板本体 / 地板 / 通道）
##   CarDashboard   仪表台（台面 / 软包 / 仪表罩 / 分缝线 / 远端出风口）
##   CarCenterStack 中控屏（屏幕 / 外框 / 遮光罩 / 中央出风口 / 屏幕文字）
##   CarHvacPanel   空调控制面板（旋钮 / 刻度环 / 指示标记 / 按键）
##   CarDoorTrim    门内饰板细节（扶手 / 储物袋 / 门把手 / 扬声器）
##   CarSeatTrim    座椅（坐垫 / 靠背 / 头枕 / 侧翼 / 分缝）
##   CarRearCabin   后舱内饰（后排靠背 / 行李厢盖板 / 后侧板 / 后围板）
##   CarDetails     细节（分模线 / 门把手 / 轮眉 / 侧裙）

## 装配顺序：外壳 → 车轮 → 灯具 → 温室 → 玻璃 → 内饰 → 仪表台 →
## 中控台 → 门内饰板 → 座椅 → 细节。
## 顺序有讲究：先长出体量，再长出框架，最后贴玻璃与饰件。
##
## `vehicle.body_source = "glb"` 时，外部件改由 ImportedCarBody 从 GLB 实例化，
## 上面这份顺序里只保留座舱 / 内饰部件；第一人称仪表、方向盘、中控与后视镜不受影响。
##
## 用函数而不是常量数组：GDScript 的 const 不接受类引用作为元素，
## 而这里需要按类型批量实例化组件。
## 每项是 [组件脚本, 节点名]，节点名显式给出，不依赖运行时反射。
static func part_order() -> Array:
	return [
		[CarShell, "BodyShell"],
		[CarWheels, "Wheels"],
		[CarLighting, "Lighting"],
		[CarGreenhouse, "Greenhouse"],
		[CarGlazing, "Glazing"],
		[CarInterior, "Interior"],
		[CarDashboard, "Dashboard"],
		[CarCenterStack, "CenterStack"],
		[CarHvacPanel, "HvacPanel"],
		[CarDoorTrim, "DoorTrim"],
		[CarSeatTrim, "SeatTrim"],
		[CarRearCabin, "RearCabin"],
		[CarDetails, "Details"],
	]

## 导入 GLB 车身时保留的座舱 / 内饰组件。
## 外部件（外壳 / 车轮 / 灯具 / 温室 / 细节）由导入模型提供，
## 仪表台、中控屏、座椅、玻璃等第一人称依赖的部件照旧装配。
static func interior_part_order() -> Array:
	return [
		[CarGlazing, "Glazing"],
		[CarInterior, "Interior"],
		[CarDashboard, "Dashboard"],
		[CarCenterStack, "CenterStack"],
		[CarHvacPanel, "HvacPanel"],
		[CarDoorTrim, "DoorTrim"],
		[CarSeatTrim, "SeatTrim"],
		[CarRearCabin, "RearCabin"],
	]

## 装配整车。scale 统一缩放所有部件。
## vehicle.body_source = "glb" 时用导入模型替换外部件；加载失败则回退全套程序化部件。
func build(scale: float = 1.0) -> void:
	self.scale = Vector3.ONE * maxf(scale, 0.05)
	var parts := part_order()
	if str(ConfigManager.get_value("vehicle", "body_source", "procedural")) == "glb":
		var imported := ImportedCarBody.new()
		imported.name = "ImportedBody"
		add_child(imported)
		imported.build(scale)
		if imported.is_loaded():
			parts = interior_part_order()
		else:
			remove_child(imported)
			imported.queue_free()
	for entry: Array in parts:
		var part: CarPart = (entry[0] as Script).new()
		part.name = entry[1]
		add_child(part)
		part.build(scale)
