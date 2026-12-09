class_name ScoreCalculator
extends RefCounted
## 纯函数算分：输入本局统计 + 关卡目标 + scoring 配置，输出分项得分、星级与奖励。
##
## 约束：不访问节点、不读写文件、不产生副作用——同样的输入永远得到同样的输出，
## 因此可以脱离游戏单独验证边界条件。
##
## 分项（各自归一到 0~1，再按 weights 加权求和）：
##   distance  已行驶里程 / 关卡目标里程
##   time      平均车速 / par_avg_speed_mps（用时为 0 时按 0 分处理）
##   clean     1 - 刮蹭次数 / clean_scrape_budget - 撞车次数 / clean_collision_budget
## 星级：只有通关才有星；总分与 star_thresholds 比较（1/2/3 星）。
## 奖励：里程奖励 + 本局收录观景点奖励 + 星级奖励，三项均为非负。

const DEFAULT_WEIGHTS := {"distance": 0.5, "time": 0.3, "clean": 0.2}
const DEFAULT_THRESHOLDS := [0.0, 0.6, 0.85]
const DEFAULT_STAR_BONUS := [0.0, 50.0, 120.0]
const DEFAULT_PAR_SPEED_MPS := 25.0
const DEFAULT_SCRAPE_BUDGET := 6.0
const DEFAULT_COLLISION_BUDGET := 3.0
const DEFAULT_PER_KM := 2.0
const DEFAULT_PER_VIEWPOINT := 30.0
const MAX_STARS := 3

## stats 来自 RunStats.snapshot()；config 来自 config/game_config.json 的 scoring 段
static func evaluate(stats: Dictionary, goal_meters: float, completed: bool, config: Dictionary,
		distance_scale: float = 1.0) -> Dictionary:
	var weights: Dictionary = config.get("weights", {}) if config.get("weights", {}) is Dictionary else {}
	var w_distance := _to_float(weights.get("distance"), float(DEFAULT_WEIGHTS["distance"]))
	var w_time := _to_float(weights.get("time"), float(DEFAULT_WEIGHTS["time"]))
	var w_clean := _to_float(weights.get("clean"), float(DEFAULT_WEIGHTS["clean"]))

	var thresholds := _thresholds(config.get("star_thresholds"))
	var par_speed := maxf(_to_float(config.get("par_avg_speed_mps"), DEFAULT_PAR_SPEED_MPS), 0.001)
	var scrape_budget := maxf(_to_float(config.get("clean_scrape_budget"), DEFAULT_SCRAPE_BUDGET), 1.0)
	var collision_budget := maxf(
		_to_float(config.get("clean_collision_budget"), DEFAULT_COLLISION_BUDGET), 1.0)
	var reward: Dictionary = config.get("reward", {}) if config.get("reward", {}) is Dictionary else {}

	var distance := maxf(_to_float(stats.get("distance"), 0.0), 0.0)
	var scaled_distance := distance * maxf(distance_scale, 0.001)
	var elapsed := maxf(_to_float(stats.get("elapsed"), 0.0), 0.0)
	var scrapes := maxi(_to_int(stats.get("scrapes"), 0), 0)
	var collisions := maxi(_to_int(stats.get("collisions"), 0), 0)
	var captures := maxi(_to_int(stats.get("captures"), 0), 0)

	# 除法保护：用时为 0 或目标为 0 时对应分项记 0，不产生无穷大
	var avg_speed := 0.0
	if elapsed > 0.001:
		avg_speed = distance / elapsed
	var distance_score := 0.0
	if goal_meters > 0.001:
		distance_score = clampf(scaled_distance / goal_meters, 0.0, 1.0)
	var time_score := clampf(avg_speed / par_speed, 0.0, 1.0)
	var clean_score := clampf(
		1.0 - float(scrapes) / scrape_budget - float(collisions) / collision_budget, 0.0, 1.0)

	var total := clampf(
		w_distance * distance_score + w_time * time_score + w_clean * clean_score, 0.0, 1.0)

	var stars := 0
	if completed:
		for i in range(MAX_STARS):
			if total >= thresholds[i]:
				stars = i + 1

	var per_km := maxf(_to_float(reward.get("per_km"), DEFAULT_PER_KM), 0.0)
	var per_viewpoint := maxf(_to_float(reward.get("per_viewpoint"), DEFAULT_PER_VIEWPOINT), 0.0)
	var star_bonus := _star_bonus(reward.get("star_bonus"), stars)
	var coins := maxi(int(round(
		distance / 1000.0 * per_km + float(captures) * per_viewpoint + star_bonus)), 0)

	return {
		"total": total,
		"stars": stars,
		"completed": completed,
		"avg_speed": avg_speed,
		"distance": distance,
		"elapsed": elapsed,
		"scrapes": scrapes,
		"collisions": collisions,
		"captures": captures,
		"fuel_used": maxf(_to_float(stats.get("fuel_used"), 0.0), 0.0),
		"parts": {
			"distance": distance_score,
			"time": time_score,
			"clean": clean_score,
		},
		"coins": coins,
		"star_bonus": star_bonus,
	}

## 星级阈值必须是三个非负且不递减的数，否则整段回退默认值
static func _thresholds(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for item: Variant in value:
			out.append(_to_float(item, -1.0))
	if out.size() != MAX_STARS:
		return DEFAULT_THRESHOLDS.duplicate()
	if out[0] < 0.0 or out[1] < out[0] or out[2] < out[1]:
		return DEFAULT_THRESHOLDS.duplicate()
	return out

static func _star_bonus(value: Variant, stars: int) -> float:
	if not (value is Array):
		return float(DEFAULT_STAR_BONUS[clampi(stars, 0, MAX_STARS)])
	var arr: Array = value
	if arr.is_empty():
		return 0.0
	return maxf(_to_float(arr[clampi(stars, 0, arr.size() - 1)], 0.0), 0.0)

static func _to_float(value: Variant, default: float) -> float:
	if value is float or value is int:
		return float(value)
	return default

static func _to_int(value: Variant, default: int) -> int:
	if value is int or value is float:
		return int(value)
	return default
