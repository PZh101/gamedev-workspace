class_name TrafficVehicle
extends Node3D
## 单辆交通车：沿路行驶的一辆车，带真实的加速/减速、跟车与被撞后的失控恢复。
##
## ## 职责边界
## 只管"我是谁、我在哪、我怎么开"：外观交给 TrafficModel，生成与回收交给 TrafficSystem，
## 跟车与避让决策交给 TrafficFollower，碰撞公式交给 TrafficPhysics。
## 本节点不访问玩家、不做碰撞判定、不碰任何 UI。
##
## ## 运动模型
## 纵向：速度朝巡航速度逼近（加速度模型，不是瞬时变速）；
##       被撞后进入 REPAIR 状态——先急刹减速、车身被撞偏，再慢慢恢复巡航。
## 横向：朝目标横向偏移逼近（换道 / 回正），横向速度有限，看起来像真的在打方向；
##       被侧刮时先被横向推开，随后自己修正回车道。
##
## ## 坐标约定
## 位置由「沿路里程 mileage + 横向偏移 lateral」决定，位姿由 TrafficPath 局部系给出；
## 车头朝切线方向（同向车）或切线反方向（对向车），坡度按切线俯仰，与玩家车辆一致。

enum State {
	CRUISE,     ## 正常巡航（跟车 / 换道）
	REPAIR,     ## 被撞后失控：急刹、偏航，随后恢复
}

## 横向修正速度上限（m/s）：换道不是瞬移
const MAX_LATERAL_SPEED := 1.4
## 横向修正加速度（m/s²）：打方向有力度上限
const LATERAL_ACCEL := 3.0
## 横向位置误差 → 期望横向速度的比例增益（1/s）
const LATERAL_GAIN := 1.5
## 车速上限（m/s）
const MAX_SPEED := 45.0

var mileage: float = 0.0
var lateral: float = 0.0
## 沿前进方向的速率（m/s，恒为正）；对向车靠 direction 区分
var speed: float = 0.0
## 巡航目标速度（m/s）：跟车让行与被撞恢复都围绕它进行
var cruise_speed: float = 0.0
## +1 = 与玩家同向（右侧车道），-1 = 对向（左侧车道）
var direction: int = 1
var length: float = 4.5
var width: float = 1.85
## 质量（kg）：碰撞按一维动量守恒交换速度
var mass: float = 1500.0
var type_id: String = "vehicle"
var state: int = State.CRUISE
## 被撞后的失控剩余时间（秒）：走完后回到巡航
var repair_timer: float = 0.0
## 目标横向偏移（换道 / 回正用），由 TrafficSystem 每帧下达
var target_lateral: float = 0.0
## 当前所属车道中心（被撞回正 / 换道后停在这里）
var lane_lateral: float = 0.0
## 出生车道中心（超完车会开回这里）
var home_lateral: float = 0.0
## 换道冷却（秒）：避免反复横跳
var lane_cooldown: float = 0.0
## 横向滑移速度（m/s）：碰撞甩出去的速度，会随回正被拉回
var lateral_vel: float = 0.0
## 是否允许主动换道避让：false = 固定在本车道（自测夹具用，避免避让逻辑把车开走）
var lane_change_enabled: bool = true

var _path: TrafficPath

## 装配入口：创建外观并摆到初始里程
func build(path: TrafficPath, spec: Dictionary, start_mileage: float,
		lane_lateral: float, move_speed: float, move_direction: int) -> void:
	_path = path
	mileage = path.wrap_mileage(start_mileage)
	lateral = lane_lateral
	target_lateral = lane_lateral
	self.lane_lateral = lane_lateral
	home_lateral = lane_lateral
	speed = maxf(move_speed, 0.0)
	cruise_speed = speed
	direction = 1 if move_direction >= 0 else -1
	length = maxf(float(spec.get("length", 4.5)), 1.0)
	width = maxf(float(spec.get("width", 1.85)), 0.6)
	mass = maxf(float(spec.get("mass", 1500.0)), 100.0)
	type_id = str(spec.get("id", "vehicle"))
	name = "Traffic_%s_%d" % [type_id, int(mileage)]
	var model := TrafficModel.build(spec)
	add_child(model)
	_apply_pose()

## 每物理帧推进：纵向按给定加速度调整速度，横向朝目标偏移修正。
## accel 是上层（跟车模型）算出的纵向加速度（m/s²，可正可负）；
## brake_limit 是被撞失控时的急刹强度（m/s²）。
func advance(delta: float, accel: float, brake_limit: float) -> void:
	if _path == null or not _path.is_ready():
		return
	if state == State.REPAIR:
		# 被撞后失控：先急刹掉速（真实司机被撞后第一反应是踩刹车稳住车身）
		speed = maxf(speed - brake_limit * delta, 0.0)
		repair_timer = maxf(repair_timer - delta, 0.0)
		if repair_timer <= 0.0:
			state = State.CRUISE
	else:
		speed = maxf(speed + accel * delta, 0.0)
		speed = minf(speed, MAX_SPEED)
	lane_cooldown = maxf(lane_cooldown - delta, 0.0)
	_advance_lateral(delta)
	mileage = _path.wrap_mileage(mileage + speed * float(direction) * delta)
	_apply_pose()

## 横向推进：位置误差 → 期望速度 → 实际速度（带加速度上限，看起来像在打方向）
func _advance_lateral(delta: float) -> void:
	var desired := clampf((target_lateral - lateral) * LATERAL_GAIN,
		-MAX_LATERAL_SPEED, MAX_LATERAL_SPEED)
	lateral_vel = move_toward(lateral_vel, desired, LATERAL_ACCEL * delta)
	lateral += lateral_vel * delta

## 纵向碰撞结算：写入沿玩家方向的新速度，并进入失控恢复。
## new_axis_speed 沿玩家行驶方向（正 = 与玩家同向，负 = 被撞得反向）；
## scatter_mps 是被撞偏的横向甩出速度（m/s，符号由调用方给）。
func apply_impact(new_axis_speed: float, scatter_mps: float) -> void:
	if new_axis_speed >= 0.0:
		direction = 1
		speed = minf(new_axis_speed, MAX_SPEED)
	else:
		direction = -1
		speed = minf(-new_axis_speed, MAX_SPEED)
	lateral_vel += scatter_mps
	target_lateral = lane_lateral
	state = State.REPAIR
	repair_timer = REPAIR_TIME

## 侧刮结算：被横向推开一点、纵向蹭掉一点速度，但车头方向不变。
## push_mps 是横向推开速度（m/s，符号由调用方给）；speed_loss 是摩擦掉速（m/s）。
func apply_scrape(push_mps: float, speed_loss: float) -> void:
	lateral_vel += push_mps
	speed = maxf(speed - absf(speed_loss), 0.0)
	target_lateral = lane_lateral

## 被撞后的失控持续时间（秒）
const REPAIR_TIME := 2.0

## 与玩家的矩形是否重叠（里程方向 + 横向方向各自按半长 / 半宽比较）
func overlaps(player_mileage: float, player_lateral: float,
		player_length: float, player_half_width: float) -> bool:
	if _path == null:
		return false
	var gap_m := absf(_path.signed_delta(mileage, player_mileage))
	var gap_l := absf(lateral - player_lateral)
	var depths := TrafficPhysics.overlap_depths(player_length, player_half_width,
		length, width, gap_m, gap_l)
	return float(depths[0]) > 0.0 and float(depths[1]) > 0.0

## 与玩家的重叠深度（米）：[纵向, 横向]，用于区分追尾与侧刮
func overlap_depths_with(player_mileage: float, player_lateral: float,
		player_length: float, player_half_width: float) -> Array:
	if _path == null:
		return [0.0, 0.0]
	var gap_m := _path.signed_delta(mileage, player_mileage)
	var gap_l := lateral - player_lateral
	return TrafficPhysics.overlap_depths(player_length, player_half_width,
		length, width, gap_m, gap_l)

## 相对玩家的沿路前后关系（>0 表示在玩家前方，按玩家行驶方向计）
func ahead_of(player_mileage: float) -> float:
	if _path == null:
		return 0.0
	return _path.signed_delta(mileage, player_mileage)

## 沿玩家行驶方向的带符号速度（对向车为负）；动量守恒用这个统一坐标
func velocity_along_player() -> float:
	return speed * float(direction)

func _apply_pose() -> void:
	var frame := _path.frame_at(mileage)
	var point: Vector3 = frame["point"]
	var tangent: Vector3 = frame["tangent"]
	var normal: Vector3 = frame["normal"]
	var forward := tangent * float(direction)
	var yaw := atan2(forward.x, -forward.z)
	var pitch := atan2(forward.y, Vector2(forward.x, forward.z).length())
	global_position = point + normal * lateral
	rotation = Vector3(pitch, -yaw, 0.0)
