class_name CockpitConfig
extends RefCounted
## 座舱配置读取工具。
##
## config/game_config.json 里的值都是 JSON 类型（数组、字典），
## 读出来必须转成 Godot 类型才能用。以前这段转换逻辑长在
## CockpitCamera.gd 里，各个组件都要"借用"它，于是形成反向依赖。
## 现在独立成静态工具，谁用谁调。

## 读取二维向量配置（JSON 数组 [x, y]），如仪表盘面板尺寸
static func vec2(section: String, key: String, fallback: Vector2) -> Vector2:
	var value: Array = ConfigManager.get_value(section, key, [fallback.x, fallback.y])
	if value.size() < 2:
		return fallback
	return Vector2(float(value[0]), float(value[1]))

## 读取三维向量配置（JSON 数组 [x, y, z]）
static func vec3(section: String, key: String, fallback: Vector3) -> Vector3:
	var value: Array = ConfigManager.get_value(section, key, [fallback.x, fallback.y, fallback.z])
	if value.size() < 3:
		return fallback
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

## 读取颜色配置（JSON 数组 [r, g, b]，分量 0~1）
static func color(section: String, key: String, fallback: Color) -> Color:
	var value: Array = ConfigManager.get_value(section, key, [fallback.r, fallback.g, fallback.b])
	if value.size() < 3:
		return fallback
	return Color(float(value[0]), float(value[1]), float(value[2]))

## 读取浮点配置
static func number(section: String, key: String, fallback: float) -> float:
	var value: Variant = ConfigManager.get_value(section, key, fallback)
	if value == null:
		return fallback
	return float(value)

## 读取整数配置
static func integer(section: String, key: String, fallback: int) -> int:
	var value: Variant = ConfigManager.get_value(section, key, fallback)
	if value == null:
		return fallback
	return int(value)
