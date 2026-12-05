extends RefCounted
## 沿路风景带（Scenic Route）：按"行驶里程"把闭环公路切成连续风景段。
## 纯数据/逻辑模块：不创建节点、不渲染，仅提供按里程查询的段信息与混合结果。
##
## 状态流转：UNSET --setup()--> READY --sample(s)--> 段信息（纯函数，无副作用）
## 边界：s 按总长取模（闭环循环）；段首/段尾与相邻段做 smoothstep 混合；
##       空配置 / 单段 / 超短段 / 负里程均有回退，不影响原有地形与植被生成。
##
## 配置格式（config/game_config.json 的 scenic_route 段）：
##   seed / segment_length_min / segment_length_max / blend_length
##   sequence: [类型 ID, ...]（按顺序循环铺满整圈）
##   types: { ID: {label, ground[3色], tree_weights, tree_density, tree_palette,
##                  tuft_tint, flower_chance, landmark, landmark_spacing} }

var _ready := false
var _total := 0.0
var _blend := 160.0
var _segments: Array = []

func is_ready() -> bool:
	return _ready

func total_length() -> float:
	return _total

func get_segments() -> Array:
	return _segments

func setup(total_length: float, cfg: Dictionary) -> void:
	_ready = false
	_segments.clear()
	_total = maxf(total_length, 1.0)
	_blend = clampf(float(cfg.get("blend_length", 160.0)), 0.0, 400.0)

	var types: Dictionary = cfg.get("types", {})
	var seq: Array = cfg.get("sequence", [])
	if types.is_empty() or seq.is_empty():
		return

	var min_len := maxf(float(cfg.get("segment_length_min", 700.0)), 200.0)
	var max_len := maxf(min_len + 1.0, float(cfg.get("segment_length_max", 1300.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 20261204))

	var s := 0.0
	var k := 0
	while s < _total - 1.0 and k < 256:
		var type_id := str(seq[k % seq.size()])
		k += 1
		if not types.has(type_id):
			continue
		var length := minf(rng.randf_range(min_len, max_len), _total - s)
		# 尾段过短时并进本段，避免生成几十米的"碎片风景"
		if _total - s - length < min_len * 0.5:
			length = _total - s
		_segments.append(_make_segment(s, length, type_id, types[type_id]))
		s += length

	# 混合带不得超过最短段的一半，保证任何位置只有一个过渡区生效
	if _segments.size() > 1:
		var shortest := float(_segments[0]["length"])
		for seg in _segments:
			shortest = minf(shortest, float(seg["length"]))
		_blend = minf(_blend, shortest * 0.5)
	_ready = not _segments.is_empty()

func _make_segment(start: float, length: float, type_id: String, cfg: Dictionary) -> Dictionary:
	return {
		"start": start,
		"length": length,
		"type": type_id,
		"label": str(cfg.get("label", type_id)),
		# 车机屏天气文案：跟着风景段走（草原晴暖 / 雪岭小雪），
		# 纯展示数据，不参与地形与植被生成。
		"weather": str(cfg.get("weather", "")),
		"weather_sub": str(cfg.get("weather_sub", "")),
		"ground": cfg.get("ground", []),
		"tree_weights": cfg.get("tree_weights", {}),
		"tree_density": clampf(float(cfg.get("tree_density", 1.0)), 0.0, 2.0),
		"tree_palette": cfg.get("tree_palette", null),
		"tuft_tint": cfg.get("tuft_tint", [1.0, 1.0, 1.0]),
		"flower_chance": clampf(float(cfg.get("flower_chance", 0.12)), 0.0, 1.0),
		"landmark": str(cfg.get("landmark", "")),
		"landmark_spacing": maxf(float(cfg.get("landmark_spacing", 260.0)), 60.0),
	}

func _index_at(s: float) -> int:
	for i in range(_segments.size()):
		var seg: Dictionary = _segments[i]
		if s < float(seg["start"]) + float(seg["length"]):
			return i
	return _segments.size() - 1

## 当前风景名（HUD 用）；未启用时返回空串
func label_at(s_m: float) -> String:
	if not _ready:
		return ""
	return str(_segments[_index_at(fposmod(s_m, _total))]["label"])

## 当前路段的天气文案（中控屏用）：{primary: 主行, secondary: 副行}
## 只取"整段所属路段"，不做过渡混合——天气是离散描述，混到一半没有意义。
func weather_at(s_m: float) -> Dictionary:
	if not _ready:
		return {"primary": "", "secondary": ""}
	var seg: Dictionary = _segments[_index_at(fposmod(s_m, _total))]
	return {
		"primary": str(seg.get("weather", "")),
		"secondary": str(seg.get("weather_sub", "")),
	}

## 按里程查询当前段（含与相邻段的过渡混合），纯函数、可重复调用
## 返回：{index, label, type, ground, tree_weights, tree_density, tree_palette,
##        tuft_tint, flower_chance, blend, local_ratio}
func sample(s_m: float) -> Dictionary:
	if not _ready:
		return {}
	var s := fposmod(s_m, _total)
	var i := _index_at(s)
	var seg: Dictionary = _segments[i]
	var local := s - float(seg["start"])
	var length := float(seg["length"])

	var w := 0.0
	var other: Dictionary = seg
	if _segments.size() > 1 and _blend > 0.0:
		if local < _blend * 0.5:
			other = _segments[(i - 1 + _segments.size()) % _segments.size()]
			w = 0.5 - local / _blend
		elif length - local < _blend * 0.5:
			other = _segments[(i + 1) % _segments.size()]
			w = 0.5 - (length - local) / _blend
		w = clampf(w * 2.0, 0.0, 1.0)
		w = w * w * (3.0 - 2.0 * w)

	return {
		"index": i,
		"label": str(seg["label"]),
		"type": str(seg["type"]),
		"ground": _mix_palette(seg["ground"], other["ground"], w),
		"tree_weights": _mix_weights(seg["tree_weights"], other["tree_weights"], w),
		"tree_density": lerpf(float(seg["tree_density"]), float(other["tree_density"]), w),
		"tree_palette": seg["tree_palette"] if w < 0.5 else other["tree_palette"],
		"tuft_tint": _mix_rgb(seg["tuft_tint"], other["tuft_tint"], w),
		"flower_chance": lerpf(float(seg["flower_chance"]), float(other["flower_chance"]), w),
		"blend": w,
		"local_ratio": clampf(local / maxf(length, 1.0), 0.0, 1.0),
	}

func _mix_palette(a: Variant, b: Variant, w: float) -> Array:
	var pa: Array = a if a is Array else []
	var pb: Array = b if b is Array else []
	if pa.is_empty():
		return pb.duplicate()
	if pb.is_empty():
		return pa.duplicate()
	var out: Array = []
	for k in range(maxi(pa.size(), pb.size())):
		out.append(_mix_rgb(pa[mini(k, pa.size() - 1)], pb[mini(k, pb.size() - 1)], w))
	return out

func _mix_rgb(a: Variant, b: Variant, w: float) -> Array:
	var ca: Array = a if a is Array else [1.0, 1.0, 1.0]
	var cb: Array = b if b is Array else [1.0, 1.0, 1.0]
	return [
		lerpf(float(ca[0]), float(cb[0]), w),
		lerpf(float(ca[1]), float(cb[1]), w),
		lerpf(float(ca[2]), float(cb[2]), w),
	]

func _mix_weights(a: Variant, b: Variant, w: float) -> Dictionary:
	var wa: Dictionary = a if a is Dictionary else {}
	var wb: Dictionary = b if b is Dictionary else {}
	var out: Dictionary = {}
	for key in wa:
		out[key] = float(wa[key]) * (1.0 - w)
	for key in wb:
		out[key] = float(out.get(key, 0.0)) + float(wb[key]) * w
	return out
