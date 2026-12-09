class_name TrafficFollower
extends RefCounted
## 车流跟车决策：给每辆交通车算出「该用多少加速度」与「该待在哪条车道」。
##
## ## 职责边界
## 只做**决策**，不移动车辆、不碰节点：输出的加速度与目标横向偏移交给 TrafficSystem
## 写进 TrafficVehicle。计算依据是 IDM 跟车模型（车距越近减得越狠）。
##
## ## 为什么不能是"固定速度"
## 固定速度的车流看起来像轨道上的模型：被撞一下就永远匀速直行。
## 真实车流会跟车、会减速、会让路、会在被撞后重新汇入，
## 这套行为全部来自 IDM 的车距反馈。

var _path: TrafficPath
var _cfg: TrafficConfig

func setup(path: TrafficPath, cfg: TrafficConfig) -> void:
	_path = path
	_cfg = cfg

## 为一辆车决策：返回 [加速度(m/s²), 目标横向偏移(m)]
## player_mileage / player_lateral / player_speed 描述玩家位置，
## 玩家本身也是同向车流里的一辆"车"，同向车必须给它让路。
func decide(v: TrafficVehicle, others: Array[TrafficVehicle],
		player_mileage: float, player_lateral: float, player_speed: float,
		lane_centers: PackedFloat32Array) -> Array:
	# 被撞失控的车不参与跟车决策：它先按自己的急刹逻辑停下来
	if v.state == TrafficVehicle.State.REPAIR:
		return [0.0, v.lane_lateral]
	var leader := _find_leader(v, others, player_mileage, player_lateral, player_speed)
	var gap := float(leader["gap"])
	var leader_speed := float(leader["speed"])
	var accel := TrafficPhysics.idm_acceleration(v.speed, v.cruise_speed,
		leader_speed, gap, _cfg.follow_min_gap_m, _cfg.follow_time_headway_s,
		_cfg.follow_max_accel, _cfg.follow_comfort_decel, _cfg.follow_emergency_decel)
	# 目标车道：默认待在当前车道；被前车压着时尝试避让到空车道
	var target := v.lane_lateral
	# 固定车道的车（自测夹具）不参与换道，只做纵向跟车
	if not v.lane_change_enabled:
		return [accel, target]
	var blocked := gap < _cfg.avoid_trigger_gap_m \
		and leader_speed < v.cruise_speed - _cfg.avoid_speed_margin
	if blocked:
		var alt := _find_clear_lane(v, others, lane_centers, player_lateral)
		if alt >= 0.0 and v.lane_cooldown <= 0.0:
			# 提交换道：车会真的开过去（横向速度有限，不是瞬移）
			v.lane_lateral = alt
			v.lane_cooldown = _cfg.lane_change_cooldown_s
			target = alt
	elif absf(v.lane_lateral - v.home_lateral) > 0.1 and v.lane_cooldown <= 0.0:
		# 障碍解除：开回原车道（真实车流也是慢慢并回去）
		v.lane_lateral = v.home_lateral
		target = v.lane_lateral
	return [accel, target]

## 找本车正前方最近的一辆车（同向且横向同一带）：没有就是玩家，再没有就是无限远
func _find_leader(v: TrafficVehicle, others: Array[TrafficVehicle],
		player_mileage: float, player_lateral: float, player_speed: float) -> Dictionary:
	var best_gap := INF
	var best_speed := v.cruise_speed
	for o in others:
		if o == v or o.direction != v.direction:
			continue
		if absf(o.lateral - v.lateral) >= (o.width + v.width) * 0.5:
			continue
		# 只有同向车才谈"前车"：gap 用沿前进方向的距离
		var gap := _gap_forward(v, o.mileage, o.length)
		if gap <= 0.0:
			continue
		if gap < best_gap:
			best_gap = gap
			best_speed = o.speed
	# 玩家：对同向车而言玩家也是前车（玩家在它前面就得让路）
	if v.direction == 1 and absf(player_lateral - v.lateral) \
			< (v.width + _cfg.player_half_width) * 0.5:
		var gap_p := _gap_forward(v, player_mileage, _cfg.player_length)
		if gap_p > 0.0 and gap_p < best_gap:
			best_gap = gap_p
			best_speed = maxf(player_speed, 0.0)
	return {"gap": best_gap, "speed": best_speed}

## 本车沿前进方向到目标里程的净间距（米）：已扣掉两车长度的一半（车头到车尾）
func _gap_forward(v: TrafficVehicle, other_mileage: float, other_length: float) -> float:
	var delta := _path.signed_delta(other_mileage, v.mileage) * float(v.direction)
	return delta - (v.length + other_length) * 0.5

## 找一条相邻的、当前没有车的车道（只找同侧车道，不跨对向车道）
func _find_clear_lane(v: TrafficVehicle, others: Array[TrafficVehicle],
		lane_centers: PackedFloat32Array, player_lateral: float) -> float:
	for center in lane_centers:
		# 只考虑与本车同侧（不跨过对向车道）
		if signf(center) != signf(v.lane_lateral):
			continue
		if absf(center - v.lane_lateral) < 0.1:
			continue
		if _lane_occupied(center, v, others, player_lateral):
			continue
		return center
	return -1.0

## 某条车道上是否有别的车（含玩家）挡着
func _lane_occupied(center: float, v: TrafficVehicle,
		others: Array[TrafficVehicle], player_lateral: float) -> bool:
	for o in others:
		if o == v:
			continue
		if absf(o.lateral - center) >= (o.width + v.width) * 0.5:
			continue
		if absf(_path.signed_delta(o.mileage, v.mileage)) < _cfg.lane_change_clear_m:
			return true
	if absf(player_lateral - center) < (_cfg.player_half_width + v.width) * 0.5:
		return true
	return false
