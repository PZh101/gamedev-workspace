class_name TrafficVehicle
extends Node3D
## 单辆交通车：持有自己的沿路里程 / 车道 / 速度，并把自己摆到路面上。
##
## ## 职责边界
## 只管"我是谁、我在哪、我往哪开"：外观交给 TrafficModel，生成与回收交给 TrafficSystem。
## 本节点不访问玩家、不做碰撞判定，也不碰任何 UI。
##
## ## 坐标约定
## 位置由「沿路里程 mileage + 横向偏移 lateral」决定，位姿由 TrafficPath 的局部系给出；
## 车头朝切线方向（同向车）或切线反方向（对向车），坡度按切线俯仰，与玩家车辆一致。

var mileage: float = 0.0
var lateral: float = 0.0
## 沿前进方向的速率（m/s，恒为正）；对向车靠 direction 区分
var speed: float = 0.0
## +1 = 与玩家同向（右侧车道），-1 = 对向（左侧车道）
var direction: int = 1
var length: float = 4.5
var width: float = 1.85
## 质量（kg）：碰撞按一维动量守恒交换速度
var mass: float = 1500.0
var type_id: String = "vehicle"

var _path: TrafficPath

## 装配入口：创建外观并摆到初始里程
func build(path: TrafficPath, spec: Dictionary, start_mileage: float,
		lane_lateral: float, move_speed: float, move_direction: int) -> void:
	_path = path
	mileage = path.wrap_mileage(start_mileage)
	lateral = lane_lateral
	speed = maxf(move_speed, 0.0)
	direction = 1 if move_direction >= 0 else -1
	length = maxf(float(spec.get("length", 4.5)), 1.0)
	width = maxf(float(spec.get("width", 1.85)), 0.6)
	mass = maxf(float(spec.get("mass", 1500.0)), 100.0)
	type_id = str(spec.get("id", "vehicle"))
	name = "Traffic_%s_%d" % [type_id, int(mileage)]
	var model := TrafficModel.build(spec)
	add_child(model)
	_apply_pose()

## 每物理帧推进里程并重摆位姿（沿路里程驱动，固定帧步长下完全确定）。
## move_speed 缺省用自身巡航速度；跟车让行时由 TrafficSystem 传入折减后的速度。
func advance(delta: float, move_speed: float = -1.0) -> void:
	if _path == null or not _path.is_ready():
		return
	var v := speed if move_speed < 0.0 else move_speed
	mileage = _path.wrap_mileage(mileage + v * float(direction) * delta)
	_apply_pose()

## 沿玩家行驶方向的带符号速度（对向车为负）；动量守恒用这个统一坐标
func velocity_along_player() -> float:
	return speed * float(direction)

## 碰撞后设置带符号速度：负号表示被撞得反向行驶，朝向随之翻转
func set_velocity_along_player(v: float) -> void:
	if v < 0.0:
		direction = -1
		speed = minf(absf(v), 120.0)
	else:
		direction = 1
		speed = minf(v, 120.0)
	_apply_pose()

## 与玩家的矩形是否重叠（里程方向 + 横向方向各自按半长 / 半宽比较）
func overlaps(player_mileage: float, player_lateral: float,
		player_length: float, player_half_width: float) -> bool:
	if _path == null:
		return false
	var gap_m := absf(_path.signed_delta(mileage, player_mileage))
	if gap_m >= (length + player_length) * 0.5:
		return false
	return absf(lateral - player_lateral) < (width * 0.5 + player_half_width)

## 相对玩家的沿路前后关系（>0 表示在玩家前方，按玩家行驶方向计）
func ahead_of(player_mileage: float) -> float:
	if _path == null:
		return 0.0
	return _path.signed_delta(mileage, player_mileage)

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
