class_name TrafficSystem
extends Node3D
## 交通车辆装配器：生成 / 回收 / 推进 / 与玩家的矩形碰撞。
##
## ## 职责边界
## 只做装配与调度：车辆节点由 TrafficVehicle 造，外观由 TrafficModel 造，
## 路径与配置分别来自 TrafficPath / TrafficConfig。本文件不含几何、不含 UI。
##
## ## 生成窗口
## 以玩家沿路里程为中心维持 `[−despawn_behind_m, +spawn_ahead_m]` 窗口：
## 车辆只在窗口前方（远处）生成，落到窗口后方即回收；闭环里程用 signed_delta 折算，
## 因此跨整圈回绕时不会把车判成"跑到身后"。
##
## ## 碰撞
## 项目内没有物理体，碰撞用「里程 + 横向」的矩形重叠自行判定：
## 命中时只减速玩家并发出 collided 信号（供结算扣驾驶分），不扣健康度、不结束游戏；
## 玩家位于观景点 / 服务区判定圈内时不判定，避免设施停车区被车流堵死。
##
## ## 确定性
## 推进与生成都由物理帧驱动，随机数走独立派生流（41 号），
## 固定帧步长（--fixed-fps）下同一份代码的行为可复现。

## 命中玩家时发出；impact_speed 为命中瞬间的玩家车速（m/s）
signal collided(impact_speed: float)

## 交通专用随机流（41 号）：不挪动植被(0/1)、地标(2)、观景点(3)、服务区(4)、路牌(31)
const RANDOM_STREAM := 41
## 生成点距玩家最近的位置占 spawn_ahead 的比例。
## 必须足够大：车在接近相机 far 的雾中生成，玩家看到的是「由远及近」而不是凭空出现。
const SPAWN_NEAR_RATIO := 0.85
const SPAWN_FAR_RATIO := 1.0
const DESPAWN_AHEAD_MARGIN := 1.2  # 超出窗口前方多少倍即回收（防止玩家急停时车越跑越远）

var _path := TrafficPath.new()
var _cfg := TrafficConfig.new()
var _rng: RandomNumberGenerator
var _vehicles: Array[TrafficVehicle] = []
var _zones: Array = []
var _player_mileage := 0.0
var _player_lateral := 0.0
var _player_speed := 0.0
var _cooldown := 0.0
## 是否正处于一次接触中（脱离重叠后才复位，保证一次接触只记一次）
var _engaged := false
var _lane_centers := PackedFloat32Array()
var _ready_to_run := false

## 装配入口：由 Main 在道路生成完成后调用一次
func setup(road: Node3D) -> void:
	_cfg = TrafficConfig.new()
	if not _cfg.enabled:
		DebugLogger.log_msg("交通车辆：未启用")
		return
	_path.setup(road.get_baked_points())
	if not _path.is_ready():
		DebugLogger.log_msg("交通车辆：道路采样点不足，未生成")
		return
	_rng = RoadRandom.make_rng(RANDOM_STREAM)
	_lane_centers = _cfg.lane_centers(road.get_road_width(),
		int(ConfigManager.get_value("road", "lanes", 4)))
	_zones = []
	if road.has_method("get_viewpoints"):
		_zones.append_array(road.get_viewpoints())
	if road.has_method("get_services"):
		_zones.append_array(road.get_services())
	_ready_to_run = true
	DebugLogger.log_msg("交通车辆：目标 %d 辆，车道中心 %s" % [
		_cfg.target_count(), str(_lane_centers)])

## 每物理帧调用：推进 → 回收 → 补足 → 碰撞判定
func update(delta: float, player_pos: Vector3, player_speed: float,
		vehicle: Node) -> void:
	if not _ready_to_run:
		return
	var info := _path.locate(player_pos)
	_player_mileage = float(info["mileage"])
	_player_lateral = float(info["lateral"])
	_player_speed = player_speed
	_cooldown = maxf(_cooldown - delta, 0.0)

	for v in _vehicles:
		v.advance(delta, _effective_speed(v))
	_recycle()
	_fill()
	_resolve_collision(player_pos, player_speed, vehicle)

func get_vehicle_count() -> int:
	return _vehicles.size()

## 玩家当前的沿路里程（自检 / 调试用）
func get_player_mileage() -> float:
	return _player_mileage

## 玩家当前的横向偏移（自检 / 调试用）
func get_player_lateral() -> float:
	return _player_lateral

## 当前窗口内的车辆快照（调试 / 验收用）
func get_vehicles() -> Array[TrafficVehicle]:
	return _vehicles

## 调试 / 验收用：在玩家前方指定偏移、横向位置与车速放一辆车（绕过随机生成与间距检查）。
## 只供 --traffic-shot 自检注入碰撞场景，正常游玩不会调用。
func debug_spawn(offset_m: float, lateral: float, move_speed: float) -> TrafficVehicle:
	if not _ready_to_run or _cfg.vehicle_types.is_empty():
		return null
	var spec: Dictionary = _cfg.vehicle_types[0]
	var v := TrafficVehicle.new()
	add_child(v)
	v.build(_path, spec, _player_mileage + offset_m, lateral, move_speed,
		1 if lateral > 0.0 else -1)
	_vehicles.append(v)
	return v

func _recycle() -> void:
	var keep: Array[TrafficVehicle] = []
	for v in _vehicles:
		var rel := v.ahead_of(_player_mileage)
		if rel < -_cfg.despawn_behind_m or rel > _cfg.spawn_ahead_m * DESPAWN_AHEAD_MARGIN:
			v.queue_free()
		else:
			keep.append(v)
	_vehicles = keep

func _fill() -> void:
	var target := _cfg.target_count()
	var attempts := 0
	while _vehicles.size() < target and attempts < _cfg.spawn_attempts:
		attempts += 1
		_try_spawn()

func _try_spawn() -> void:
	if _cfg.vehicle_types.is_empty() or _lane_centers.is_empty():
		return
	var mileage := _player_mileage + _cfg.spawn_ahead_m * _rng.randf_range(
		SPAWN_NEAR_RATIO, SPAWN_FAR_RATIO)
	var spec := _pick_spec()
	if spec.is_empty():
		return
	var lane := _pick_lane()
	var lateral := _lane_centers[lane]
	var direction := 1 if lateral > 0.0 else -1
	var move_speed := _rng.randf_range(_cfg.speed_min, _cfg.speed_max)
	if not _is_free(mileage, lateral, float(spec["length"]), float(spec["width"])):
		return
	var v := TrafficVehicle.new()
	add_child(v)
	v.build(_path, spec, mileage, lateral, move_speed, direction)
	_vehicles.append(v)

## 车型抽取：按 model_replace_ratio 在「已导入素材」与「占位几何体」之间随机选，
## 任一组为空时退回另一组（配置里一种车型都没填也不会生成空车）。
func _pick_spec() -> Dictionary:
	var models := _cfg.model_types
	var placeholders := _cfg.placeholder_types
	if models.is_empty() and placeholders.is_empty():
		return {}
	var use_model := _rng.randf() < _cfg.model_replace_ratio
	var pool := models if use_model else placeholders
	if pool.is_empty():
		pool = models if not models.is_empty() else placeholders
	return pool[_rng.randi_range(0, pool.size() - 1)]

## 一维动量守恒：沿玩家行驶方向，两车 u1/u2 按质量 m1/m2 与恢复系数 e 求碰后速度。
##   v1 = ((m1 - e·m2)·u1 + (1+e)·m2·u2) / (m1 + m2)
##   v2 = ((m2 - e·m1)·u2 + (1+e)·m1·u1) / (m1 + m2)
## e=0 完全非弹性（碰后同速），e=1 完全弹性。返回 [玩家碰后速度, 交通车碰后速度]。
## 纯函数：不访问节点，边界由调用方保证 m1/m2 > 0、e ∈ [0,1]。
static func collide_velocities(u1: float, u2: float, m1: float, m2: float,
		restitution: float) -> Array:
	var total := maxf(m1 + m2, 0.001)
	var e := clampf(restitution, 0.0, 1.0)
	var v1 := ((m1 - e * m2) * u1 + (1.0 + e) * m2 * u2) / total
	var v2 := ((m2 - e * m1) * u2 + (1.0 + e) * m1 * u1) / total
	return [v1, v2]

## 车道按 oncoming_ratio 分配：命中概率内放对向（左侧）车道，否则放同向（右侧）
func _pick_lane() -> int:
	var oncoming: Array[int] = []
	var same: Array[int] = []
	for i in range(_lane_centers.size()):
		if _lane_centers[i] < 0.0:
			oncoming.append(i)
		else:
			same.append(i)
	var want_oncoming := _rng.randf() < _cfg.oncoming_ratio
	var pool := oncoming if (want_oncoming and not oncoming.is_empty()) else same
	if pool.is_empty():
		pool = oncoming
	if pool.is_empty():
		return 0
	return pool[_rng.randi_range(0, pool.size() - 1)]

## 目标位置是否与已有车辆 / 玩家过近（同一横向带内按 min_gap 判定）
func _is_free(mileage: float, lateral: float, length: float, width: float) -> bool:
	for v in _vehicles:
		if absf(v.lateral - lateral) >= (v.width + width) * 0.5:
			continue
		if absf(_path.signed_delta(v.mileage, mileage)) < _cfg.min_gap_m:
			return false
	if absf(lateral - _player_lateral) < (width * 0.5 + _cfg.player_half_width) \
			and absf(_path.signed_delta(mileage, _player_mileage)) \
			< (_cfg.player_length + length) * 0.5 + _cfg.min_gap_m:
		return false
	return true

## 跟车让行：前方同车道（同向）有车或玩家时，本车速度不超过对方，
## 避免后车从玩家 / 前车身上开过去。只降速不加速，也不改道。
func _effective_speed(v: TrafficVehicle) -> float:
	var cap := v.speed
	var dir := float(v.direction)
	for other in _vehicles:
		if other == v or other.direction != v.direction:
			continue
		if absf(other.lateral - v.lateral) >= (other.width + v.width) * 0.5:
			continue
		var gap := _path.signed_delta(other.mileage, v.mileage) * dir
		if gap <= 0.0 or gap > _cfg.min_gap_m:
			continue
		cap = minf(cap, other.speed)
	# 玩家在前方同一横向带内：不让车流穿过玩家
	if absf(_player_lateral - v.lateral) < (v.width * 0.5 + _cfg.player_half_width):
		var gap_p := _path.signed_delta(_player_mileage, v.mileage) * dir
		if gap_p > 0.0 and gap_p <= _cfg.min_gap_m:
			cap = minf(cap, maxf(_player_speed * dir, 0.0))
	return maxf(cap, 0.0)

func _resolve_collision(player_pos: Vector3, player_speed: float, vehicle: Node) -> void:
	if vehicle == null:
		return
	var in_zone := _inside_zone(player_pos)
	var blocked := false
	for v in _vehicles:
		if not v.overlaps(_player_mileage, _player_lateral,
				_cfg.player_length, _cfg.player_half_width):
			continue
		# 重叠期间持续限速：玩家前进车速不超过对方沿玩家方向的车速，
		# 避免"减速后仍从车身里穿过去"；玩家仍可转向 / 刹车 / 倒车脱离重叠区
		blocked = true
		if vehicle.has_method("set_speed_cap"):
			vehicle.set_speed_cap(maxf(v.velocity_along_player(), 0.0))
		# 一次接触只记一次：必须先脱离重叠、且冷却结束，才允许再次计数
		if in_zone or _cooldown > 0.0 or _engaged:
			continue
		_cooldown = _cfg.cooldown_s
		_engaged = true
		# 一维动量守恒：同时更新玩家与交通车的速度（质量差决定谁被撞退多少）
		var u2: float = v.velocity_along_player()
		var pair := collide_velocities(player_speed, u2,
			_cfg.player_mass, v.mass, _cfg.restitution)
		var player_after: float = pair[0]
		var traffic_after: float = pair[1]
		if vehicle.has_method("apply_collision_velocity"):
			vehicle.apply_collision_velocity(player_after)
		v.set_velocity_along_player(traffic_after)
		DebugLogger.log_msg("撞上前车：%s（质量 %.0fkg），动量守恒后 玩家 %.1f→%.1f m/s，前车 %.1f→%.1f m/s" % [
			v.type_id, v.mass, player_speed, player_after, u2, traffic_after])
		collided.emit(absf(player_speed - u2))
		return
	if not blocked:
		_engaged = false
		if vehicle.has_method("set_speed_cap"):
			vehicle.set_speed_cap(-1.0)

## 玩家是否位于观景点 / 服务区判定圈内（圈内不做碰撞判定）
func _inside_zone(pos: Vector3) -> bool:
	for zone: Variant in _zones:
		if not (zone is Dictionary):
			continue
		var d: Dictionary = zone
		var c: Vector3 = d["center"]
		if Vector2(c.x - pos.x, c.z - pos.z).length() <= float(d["radius"]):
			return true
	return false
