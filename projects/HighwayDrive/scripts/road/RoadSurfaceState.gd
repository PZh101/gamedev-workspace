class_name RoadSurfaceState
extends RefCounted
## 路面地表状态：按位置判定当前路面是 干 / 湿（跨水）/ 雪，并给出抓地系数。
##
## ## 为什么需要它
## 旧版车辆只有一个全局抓地上限，雪段、桥面水面与干路手感完全一样，
## "路过雪岭垭口"只剩视觉上的地面变色。本模块把"当前路面是什么"
## 收敛成一个纯数据查询，物理（VehicleController）与表现（轮下粒子）
## 各取所需，互不依赖。
##
## ## 判定规则
##   雪    ：ScenicRoute 启用时，按里程查当前风景段 type == "snow"；
##           未启用风景带时全程按干路处理（与旧版行为一致）。
##   湿（跨水）：位置距河流中心 < water_half（正驶过水面之上的路段）。
##           用地形系统已有的 is_water 查询，不重复实现河流近邻。
##   干    ：其余情况。
##
## ## 抓地系数配置化
## 系数缩放转向横摆率与刹车减速度：1.0 = 干路基准；
## 水面/雪面由 config "surface" 段读取，改数值即调手感，不动代码。

enum Kind { DRY, WET, SNOW }

var _terrain  # TerrainSystem 实例（is_water 查询用，可为 null）
var _route = null  # ScenicRoute 实例（雪段查询用，可为 null）

## 注入依赖：地形系统（水面判定）与沿路风景带（雪段判定）
func setup(terrain, route) -> void:
	_terrain = terrain
	_route = route

## 判定某世界坐标处的路面状态
func kind_at(pos: Vector3, road_s: float) -> Kind:
	# 水面优先：桥面正跨河道时按湿滑处理（雪天过水桥仍是湿滑占优）
	if _terrain != null and _terrain.has_method("is_water") and _terrain.is_water(pos.x, pos.z):
		return Kind.WET
	if _route != null and _route.is_ready() and road_s >= 0.0:
		var info: Dictionary = _route.sample(road_s)
		if not info.is_empty() and str(info.get("type", "")) == "snow":
			return Kind.SNOW
	return Kind.DRY

## 某状态的抓地系数（0~1）
func grip_of(kind: Kind) -> float:
	var section := "surface"
	match kind:
		Kind.WET:
			return clampf(float(ConfigManager.get_value(section, "grip_water", 0.55)), 0.05, 1.0)
		Kind.SNOW:
			return clampf(float(ConfigManager.get_value(section, "grip_snow", 0.65)), 0.05, 1.0)
		_:
			return 1.0

## 便捷查询：位置处的抓地系数
func grip_at(pos: Vector3, road_s: float) -> float:
	return grip_of(kind_at(pos, road_s))
