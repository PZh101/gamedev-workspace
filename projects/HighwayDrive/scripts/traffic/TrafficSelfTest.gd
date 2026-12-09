class_name TrafficSelfTest
extends Node
## 交通系统自检（仅 --traffic-shot 启用）：造场景 → 采样 → 打印结论。
##
## ## 职责边界
## 只做「造场景 / 采样 / 打印」三件事：不参与交通车决策，也不改 TrafficSystem 的行为。
## 被撞车「减速 → 回正 → 恢复巡航」完全由 TrafficFollower / TrafficVehicle 产生，
## 本脚本只是把这条链路的结果打印出来供无人值守验收。
##
## ## 为什么自带转向
## 验收要「玩家真的撞上去」才成立，而弯道上不打方向必然驶离车道：
## 半径 2000m 的环道直行 4 秒就能偏出 11m，撞不上就验不出结论。
## 这里按「航向误差 + 横向误差」做一次纯追踪转向，把玩家稳在本车道内。
##
## ## 与其它自检的关系
## Main.gd 只负责挂载本节点并启动，采样节奏、参数与判定全在本文件内。

## 转向增益：航向误差（弧度）→ 方向输入（-1 左 / 1 右）
const HEADING_GAIN := 1.8
## 转向增益：横向误差（米）→ 方向输入
const LATERAL_GAIN := 0.22
## 注入测试车的初速（m/s）：明显低于玩家巡航速度，模拟「前方一辆慢车」
const BLOCKER_SPEED := 8.0
## 注入测试车的初始间距（米）：够远让玩家追上，又不至于等太久
const BLOCKER_GAP := 25.0
## 碰撞过程的采样间隔（秒）与次数
const SAMPLE_INTERVAL := 0.5
const SAMPLE_COUNT := 10
## 被撞车恢复过程的采样间隔（秒）与次数
const RECOVER_INTERVAL := 0.5
const RECOVER_COUNT := 12
## 跟车过程的采样间隔（秒）与次数
const FOLLOW_INTERVAL := 0.6
const FOLLOW_COUNT := 4

var _traffic: TrafficSystem
var _vehicle: Node3D
var _road: Node3D
## 循迹目标横向偏移（米）：取注入测试车时玩家的位置，保证两者同车道
var _target_lateral := 0.0
var _autopilot := false
## 被撞的测试车（恢复阶段继续采样）
var _blocker: TrafficVehicle = null

func setup(traffic: TrafficSystem, vehicle: Node3D, road: Node3D) -> void:
	_traffic = traffic
	_vehicle = vehicle
	_road = road

## 启动自检流程（协程）：跑完打印结果后退出游戏
func run() -> void:
	if _traffic == null or _vehicle == null or _road == null:
		get_tree().quit()
		return
	await get_tree().create_timer(0.6).timeout
	_target_lateral = _traffic.get_player_lateral()
	_autopilot = true
	Input.action_press("throttle", 1.0)
	await get_tree().create_timer(2.5).timeout
	await _capture("traffic_01_drive")
	_report_traffic()
	_report_pure_math()
	await _report_collision()
	await _report_recovery()
	await _report_following()
	Input.action_release("throttle")
	_release_steer()
	await get_tree().process_frame
	get_tree().quit()

## ---------------------------------------------------------------- 每帧转向

## 循迹转向：航向误差（对准道路切线）+ 横向误差（回到目标车道）
func _physics_process(_delta: float) -> void:
	if not _autopilot or _vehicle == null or _road == null:
		return
	var pos: Vector3 = _vehicle.global_position
	var info: Dictionary = _road.sample_road(pos)
	var tangent: Vector3 = info["tangent"]
	var lateral: float = info["lateral"]
	var yaw: float = -_vehicle.rotation.y
	var forward := Vector3(sin(yaw), 0.0, -cos(yaw))
	var flat_tangent := Vector3(tangent.x, 0.0, tangent.z)
	if flat_tangent.length_squared() < 0.0001:
		return
	flat_tangent = flat_tangent.normalized()
	# 切线偏在车头右侧（+X 侧）时 cross.y 为负，取负号后即为「该往右打多少」
	var heading_err := atan2(-forward.cross(flat_tangent).y, forward.dot(flat_tangent))
	# lateral 沿道路法线（右侧为正），目标在右侧时 lateral_err 为正 → 往右打
	var lateral_err := _target_lateral - lateral
	var amount := clampf(heading_err * HEADING_GAIN + lateral_err * LATERAL_GAIN, -1.0, 1.0)
	_apply_steer(amount)

func _apply_steer(amount: float) -> void:
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if amount >= 0.0:
		Input.action_press("steer_right", amount)
	else:
		Input.action_press("steer_left", -amount)

func _release_steer() -> void:
	Input.action_release("steer_left")
	Input.action_release("steer_right")

## ---------------------------------------------------------------- 采样报告

## 车流总体情况：数量、车型、最近一辆车的相对位置
func _report_traffic() -> void:
	var count := _traffic.get_vehicle_count()
	var nearest := ""
	var best := INF
	var types: Array[String] = []
	for v in _traffic.get_vehicles():
		types.append(v.type_id)
		var rel := v.ahead_of(_traffic.get_player_mileage())
		if absf(rel) < absf(best):
			best = rel
			nearest = "%s lateral=%.2f speed=%.1f dir=%d" % [
				v.type_id, v.lateral, v.speed, v.direction]
	print("TRAFFIC_SELFTEST count=%d types=%s nearest=%s rel=%.1f" % [
		count, ",".join(types), nearest, best])

## 纯函数校验：动量守恒、碰撞分类、IDM 跟车
func _report_pure_math() -> void:
	# 等式两边总动量相等
	var p := TrafficPhysics.longitudinal_impulse(20.0, 0.0, 1400.0, 6000.0, 0.2)
	var p_before := 1400.0 * 20.0
	var p_after := 1400.0 * float(p[0]) + 6000.0 * float(p[1])
	print("TRAFFIC_MOMENTUM before=%.1f after=%.1f delta=%.6f v1=%.3f v2=%.3f" % [
		p_before, p_after, absf(p_after - p_before), float(p[0]), float(p[1])])
	# 追尾（纵向压入浅、横向整段重叠）判纵向，侧刮（横向压入浅）判横向
	var hit_long := TrafficPhysics.classify(0.6, 1.7, 4.3, 1.7)
	var hit_side := TrafficPhysics.classify(2.0, 0.3, 4.3, 1.7)
	print("TRAFFIC_HITCLASS long=%d side=%d" % [hit_long, hit_side])
	# 同一车速下车距越近加速度越负（必须减速），远到一定程度转正（恢复巡航）
	var a_near := TrafficPhysics.idm_acceleration(25.0, 25.0, 0.0, 8.0,
		6.0, 1.6, 2.2, 3.5, 8.0)
	var a_mid := TrafficPhysics.idm_acceleration(25.0, 25.0, 0.0, 25.0,
		6.0, 1.6, 2.2, 3.5, 8.0)
	var a_far := TrafficPhysics.idm_acceleration(25.0, 25.0, 25.0, 200.0,
		6.0, 1.6, 2.2, 3.5, 8.0)
	print("TRAFFIC_IDM near=%.2f mid=%.2f far=%.2f" % [a_near, a_mid, a_far])

## 追尾场景：注入一辆慢车，验证「命中 → 玩家被限速 → 被撞车减速后恢复巡航」
func _report_collision() -> void:
	var hits := [0]
	var on_hit := func(_speed: float) -> void:
		hits[0] += 1
	_traffic.collided.connect(on_hit)
	var speed_before: float = _vehicle.get_speed()
	_blocker = _traffic.debug_spawn(BLOCKER_GAP, _target_lateral, BLOCKER_SPEED)
	var blocker_before: float = _blocker.velocity_along_player() if _blocker != null else 0.0
	var samples: Array[String] = []
	for i in range(SAMPLE_COUNT):
		await get_tree().create_timer(SAMPLE_INTERVAL).timeout
		if _blocker == null:
			continue
		# 「车速 / 纵向间距 / 横向偏差」：
		# 车速多次变化说明它在减速恢复；横向偏差应始终很小（说明确实同车道）
		samples.append("%.1f/%.1f/%.2f" % [
			_blocker.velocity_along_player(),
			_blocker.ahead_of(_traffic.get_player_mileage()),
			_blocker.lateral - _target_lateral])
		# 命中之后解锁换道：真实车流里被撞车会绕开堵住自己的障碍物，
		# 否则它与玩家会互相锁死（玩家被限速到 0，车又被前车挡住）
		if hits[0] > 0:
			_blocker.lane_change_enabled = true
	await _capture("traffic_02_collision")
	var blocker_after: float = _blocker.velocity_along_player() if _blocker != null else 0.0
	var block_rel: float = _blocker.ahead_of(_traffic.get_player_mileage()) \
		if _blocker != null else INF
	print("TRAFFIC_COLLISION hits=%d speed_before=%.1f speed_after=%.1f blocker=%.1f→%.1f gap=%.1f" % [
		hits[0], speed_before, _vehicle.get_speed(), blocker_before, blocker_after, block_rel])
	print("TRAFFIC_BLOCKER_SERIES samples=%s" % [",".join(samples)])

## 恢复场景：被撞车减速后应重新汇入车流（换道绕开 + 回到巡航速度）
func _report_recovery() -> void:
	if _blocker == null:
		return
	var samples: Array[String] = []
	for i in range(RECOVER_COUNT):
		await get_tree().create_timer(RECOVER_INTERVAL).timeout
		if _blocker == null:
			continue
		samples.append("%.1f/%.2f" % [
			_blocker.velocity_along_player(),
			_blocker.lateral - _target_lateral])
	print("TRAFFIC_RECOVER cruise=%.1f samples=%s" % [
		_blocker.cruise_speed, ",".join(samples)])

## 跟车场景：找一对同向相邻车，看后车是否随前车调整车速
func _report_following() -> void:
	var follower := _find_follower_pair()
	if follower.size() != 2:
		print("TRAFFIC_FOLLOW no_pair")
		return
	var back: TrafficVehicle = follower[0]
	var front: TrafficVehicle = follower[1]
	var pairs: Array[String] = []
	for i in range(FOLLOW_COUNT):
		await get_tree().create_timer(FOLLOW_INTERVAL).timeout
		pairs.append("%.1f/%.1f" % [back.speed, front.ahead_of(back.mileage)])
	print("TRAFFIC_FOLLOW back_cruise=%.1f series=%s" % [
		back.cruise_speed, ",".join(pairs)])

## 找一对同向相邻车（后车 + 前车），用于验证跟车行为
func _find_follower_pair() -> Array:
	var same: Array[TrafficVehicle] = []
	for v in _traffic.get_vehicles():
		if v.direction == 1:
			same.append(v)
	var best_back: TrafficVehicle = null
	var best_front: TrafficVehicle = null
	var best_gap := INF
	for i in range(same.size()):
		for j in range(same.size()):
			if i == j:
				continue
			var back := same[i]
			var front := same[j]
			# 同一横向带（同一车道）+ 前车在后车前方
			if absf(back.lateral - front.lateral) >= (back.width + front.width) * 0.5:
				continue
			var gap := front.ahead_of(back.mileage)
			if gap <= 0.0:
				continue
			if gap < best_gap:
				best_gap = gap
				best_back = back
				best_front = front
	if best_back == null:
		return []
	return [best_back, best_front]

## 截图：自检现场留档（与 Main 的其它自检共用 res://_shots 目录）
func _capture(shot_name: String) -> void:
	var dir := ProjectSettings.globalize_path("res://_shots")
	DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [dir, shot_name])
