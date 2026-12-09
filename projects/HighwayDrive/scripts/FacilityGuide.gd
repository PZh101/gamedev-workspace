class_name FacilityGuide
extends RefCounted
## 车机屏导航逻辑：算出「下一个服务区 / 下一个未收录观景点」的沿路距离。
##
## ## 为什么用沿路里程而不是直线距离
## 设施都挂在闭环公路旁边，直线距离会「抄近道」——车在弯道另一侧时，
## 明明要绕一大圈才能到，直线距离却报得很近。按闭环里程差取「前方最近」，
## 与玩家实际要开的距离一致；里程越过整圈后自动回绕（fposmod）。
##
## ## 职责边界
## 纯计算，不碰 UI：输入设施纯数据列表 + 当前里程 + 已收录 id，
## 输出两行文案，由 Main 转给车机屏显示。

var _services: Array = []
var _viewpoints: Array = []
var _total_length := 0.0
var _distance_scale := 1.0

func setup(services: Array, viewpoints: Array, total_length: float,
		distance_scale: float = 1.0) -> void:
	_services = services
	_viewpoints = viewpoints
	_total_length = maxf(total_length, 1.0)
	_distance_scale = maxf(distance_scale, 0.001)

## 返回 {"service": "服务区 320m", "viewpoint": "观景点 480m"}。
## 已到达（里程差在判定半径内）显示「已到达」；观景点全部收录后显示「已全部收录」。
func update(distance: float, captured_ids: Array) -> Dictionary:
	var captured: Dictionary = {}
	for id in captured_ids:
		captured[str(id)] = true

	# 没有服务区（无尽公路 / 燃油关闭）时返回空串，由 Main 决定主副行内容
	var service_text := ""
	var nearest := _nearest(distance, _services)
	if not nearest["zone"].is_empty():
		service_text = _line("服务区", nearest)

	var viewpoint_text := ""
	if not _viewpoints.is_empty():
		var remaining: Array = []
		for zone in _viewpoints:
			if not captured.has(str(zone.get("id", ""))):
				remaining.append(zone)
		if remaining.is_empty():
			viewpoint_text = "观景点 已全部收录"
		else:
			viewpoint_text = _line("观景点", _nearest(distance, remaining))

	return {"service": service_text, "viewpoint": viewpoint_text}

## 前方最近的设施：沿路里程差最小的一处（闭环回绕）
func _nearest(distance: float, zones: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_delta := INF
	for zone in zones:
		var delta := fposmod(float(zone.get("mileage", 0.0)) - distance, _total_length)
		if delta < best_delta:
			best_delta = delta
			best = zone
	return {"zone": best, "delta": best_delta}

func _line(title: String, nearest: Dictionary) -> String:
	var zone: Dictionary = nearest["zone"]
	var delta: float = nearest["delta"] * _distance_scale
	if delta <= float(zone.get("radius", 0.0)):
		return "%s 已到达" % title
	if delta < 1000.0:
		return "%s %dm" % [title, int(round(delta))]
	return "%s %.1fkm" % [title, delta / 1000.0]
