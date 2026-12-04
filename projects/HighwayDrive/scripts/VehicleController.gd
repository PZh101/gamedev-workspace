extends Node3D

signal speed_changed(speed: float)
signal distance_changed(distance: float)
signal state_changed(state: int)
signal steer_changed(steer_angle: float)

enum State { NORMAL, BOUNDARY_HIT }

const CAR_HALF_WIDTH := 0.75
const BOUNDARY_MARGIN := 0.6
const VEHICLE_Y := 1.0
const RECOVERY_RATIO := 0.85

var _road: Node3D
var _state: int = State.NORMAL
var _speed: float = 0.0
var _distance: float = 0.0
var _yaw: float = 0.0
var _steer_angle: float = 0.0

var _base_speed: float = 30.0
var _initial_speed: float = 0.0
var _accel_rate: float = 15.0
var _accel_taper: float = 0.85
var _wheelbase: float = 2.7
var _max_lateral_accel: float = 9.0
var _max_steer_angle: float = 0.5
var _steer_rate: float = 1.5
var _steer_return_rate: float = 2.5
var _wall_decel: float = 30.0
var _crawl_accel: float = 4.0

func _ready() -> void:
	_base_speed = ConfigManager.get_value("vehicle", "base_speed", 30.0)
	_initial_speed = ConfigManager.get_value("vehicle", "initial_speed", 0.0)
	_accel_rate = ConfigManager.get_value("vehicle", "accel_rate", 15.0)
	_accel_taper = ConfigManager.get_value("vehicle", "accel_taper", 0.85)
	_wheelbase = ConfigManager.get_value("vehicle", "wheelbase", 2.7)
	_max_lateral_accel = ConfigManager.get_value("vehicle", "max_lateral_accel", 9.0)
	_max_steer_angle = ConfigManager.get_value("vehicle", "max_steer_angle", 0.5)
	_steer_rate = ConfigManager.get_value("vehicle", "steer_rate", 1.5)
	_steer_return_rate = ConfigManager.get_value("vehicle", "steer_return_rate", 2.5)
	_wall_decel = ConfigManager.get_value("boundary", "wall_friction_decel", 30.0)
	_crawl_accel = ConfigManager.get_value("boundary", "crawl_accel", 4.0)

func initialize(road: Node3D) -> void:
	_road = road
	_speed = _initial_speed
	_steer_angle = 0.0
	_yaw = _road.get_start_yaw()
	global_position = _road.get_start_point() + Vector3(0.0, VEHICLE_Y, 0.0)
	rotation.y = -_yaw

func _physics_process(delta: float) -> void:
	if _road == null:
		return

	_update_steering(delta)
	_move(delta)
	_resolve_boundary(delta)
	speed_changed.emit(_speed)
	distance_changed.emit(_distance)

func _update_steering(delta: float) -> void:
	var steer_input := Input.get_axis("steer_left", "steer_right")
	if absf(steer_input) > 0.01:
		_steer_angle += steer_input * _steer_rate * delta
	else:
		_steer_angle = move_toward(_steer_angle, 0.0, _steer_return_rate * delta)
	_steer_angle = clampf(_steer_angle, -_max_steer_angle, _max_steer_angle)

	var steer_ratio := _steer_angle / _max_steer_angle
	# 真实转向：自行车运动学 ω = v·tanδ/L，同时受轮胎抓地上限 a_lat = v·ω ≤ a_max 约束
	# 低速转向灵敏，高速横摆率自动变小；静止时无法改变航向（与真车一致）
	var yaw_kinematic: float = _speed * tan(_max_steer_angle) / _wheelbase
	var yaw_grip: float = _max_lateral_accel / maxf(_speed, 1.0)
	_yaw += steer_ratio * minf(yaw_kinematic, yaw_grip) * delta
	steer_changed.emit(_steer_angle)

func _move(delta: float) -> void:
	var forward := Vector3(sin(_yaw), 0.0, -cos(_yaw))
	global_position += forward * _speed * delta
	_distance += _speed * delta
	rotation.y = -_yaw

func _resolve_boundary(delta: float) -> void:
	var road_info: Dictionary = _road.sample_road(global_position)
	var lateral: float = road_info["lateral"]
	var limit: float = _road.get_road_width() * 0.5 - CAR_HALF_WIDTH - BOUNDARY_MARGIN

	if absf(lateral) > limit:
		# 护栏物理：位置贴回路面，转向权仍归玩家；
		# 刮蹭摩擦损失随速度降低而衰减，与怠速蠕行驱动对抗——
		# 高速撞墙迅速掉速直至接近停车，低速仍能缓慢挪动打方向脱出，无死锁
		var normal: Vector3 = road_info["normal"]
		var direction := 1.0 if lateral > 0.0 else -1.0
		global_position = road_info["point"] + normal * (limit * direction) + Vector3(0.0, VEHICLE_Y, 0.0)
		rotation.y = -_yaw
		var friction: float = _wall_decel * clampf(_speed / 8.0, 0.0, 1.0)
		_speed = clampf(_speed + (_crawl_accel - friction) * delta, 0.0, _base_speed)
		if _state != State.BOUNDARY_HIT:
			_state = State.BOUNDARY_HIT
			state_changed.emit(_state)
			DebugLogger.log_msg("刮蹭护栏，持续减速中")
	else:
		if _state == State.BOUNDARY_HIT and absf(lateral) < limit * RECOVERY_RATIO:
			_state = State.NORMAL
			state_changed.emit(_state)
			DebugLogger.log_msg("脱离护栏，恢复加速")

	if _state == State.NORMAL:
		# 动力随速度提升衰减（功率受限），接近极速时加速趋于平缓
		var speed_ratio := clampf(_speed / _base_speed, 0.0, 1.0)
		var accel: float = maxf(_accel_rate * (1.0 - _accel_taper * speed_ratio), _accel_rate * (1.0 - _accel_taper))
		_speed = minf(_speed + accel * delta, _base_speed)
