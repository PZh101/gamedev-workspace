extends Node3D

signal speed_changed(speed: float)
signal distance_changed(distance: float)
signal state_changed(state: int)
signal steer_changed(steer_angle: float)
signal parking_changed(active: bool)
## 地表状态变化（RoadSurfaceState.Kind：0干 / 1湿 / 2雪）。轮下粒子与
## 打滑提示只监听此信号做表现，不自行判定地表。
signal surface_changed(kind: int)
## 纵向加速度（m/s²）：正为加速、负为减速。逻辑层只输出物理量，
## 平滑、阈值判断与视觉表现全部交给驾驶舱层，保证逻辑与表现解耦。
signal acceleration_changed(accel: float)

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
var _parking := false
var _prev_speed: float = 0.0
var _accel: float = 0.0

var _base_speed: float = 30.0
var _initial_speed: float = 0.0
var _wheelbase: float = 2.7
var _max_lateral_accel: float = 9.0
var _max_steer_angle: float = 0.5
var _steer_rate: float = 1.5
var _steer_return_rate: float = 2.5
var _wall_decel: float = 30.0
var _low_speed_steer_floor: float = 2.0  # 贴墙低速脱困：BOUNDARY_HIT 时转向计算的最低等效速度
var _surface_state: RoadSurfaceState  # 地表状态查询（干/湿/雪 + 抓地系数）
var _last_surface_kind: int = 0
var _pitch: float = 0.0
var _slope_gravity: float = 6.0

# 动力总成参数（由 tuning_shop 按装备 ID 切换，为商城升级预留）
var _throttle_rate: float = 12.0        # 满油门加速度 m/s²
var _throttle_taper: float = 0.85       # 高速功率衰减
var _brake_rate: float = 22.0           # 满刹车减速度 m/s²
var _coast_drag: float = 0.6            # 滑行滚动阻力 m/s²
var _coast_drag_speed_coef: float = 0.015  # 风阻系数（随速度线性增长）

func _ready() -> void:
	_base_speed = ConfigManager.get_value("vehicle", "base_speed", 30.0)
	_initial_speed = ConfigManager.get_value("vehicle", "initial_speed", 0.0)
	_wheelbase = ConfigManager.get_value("vehicle", "wheelbase", 2.7)
	_max_lateral_accel = ConfigManager.get_value("vehicle", "max_lateral_accel", 9.0)
	_max_steer_angle = ConfigManager.get_value("vehicle", "max_steer_angle", 0.5)
	_steer_rate = ConfigManager.get_value("vehicle", "steer_rate", 1.5)
	_steer_return_rate = ConfigManager.get_value("vehicle", "steer_return_rate", 2.5)
	_wall_decel = ConfigManager.get_value("boundary", "wall_friction_decel", 30.0)
	_low_speed_steer_floor = ConfigManager.get_value("vehicle", "low_speed_steer_floor", 2.0)
	_slope_gravity = ConfigManager.get_value("vehicle", "slope_gravity", 6.0)
	_coast_drag = ConfigManager.get_value("vehicle", "coast_drag", 0.6)
	_coast_drag_speed_coef = ConfigManager.get_value("vehicle", "coast_drag_speed_coef", 0.015)
	_load_tuning()

## 动力总成切换：按 tuning_shop.equipped 的装备 ID 读取发动机/刹车系数。
## 后续商城系统购买升级后，只需改写 equipped（或经关卡覆盖注入）即可生效。
func _load_tuning() -> void:
	var engines: Dictionary = ConfigManager.get_value("tuning_shop", "engines", {})
	var brakes: Dictionary = ConfigManager.get_value("tuning_shop", "brakes", {})
	var equipped: Dictionary = ConfigManager.get_value("tuning_shop", "equipped",
		{"engine": "stock", "brake": "stock"})
	var engine: Dictionary = engines.get(str(equipped.get("engine", "stock")), {})
	var brake: Dictionary = brakes.get(str(equipped.get("brake", "stock")), {})
	_throttle_rate = float(engine.get("throttle_rate", _throttle_rate))
	_throttle_taper = float(engine.get("throttle_taper", _throttle_taper))
	_brake_rate = float(brake.get("brake_rate", _brake_rate))
	DebugLogger.log_msg("动力总成：发动机=%s（%.1f m/s²）刹车=%s（%.1f m/s²）" % [
		str(equipped.get("engine", "stock")), _throttle_rate,
		str(equipped.get("brake", "stock")), _brake_rate])

func initialize(road: Node3D) -> void:
	_road = road
	_surface_state = RoadSurfaceState.new()
	_surface_state.setup(_road.get_terrain(), _road.get_route())
	_speed = _initial_speed
	_prev_speed = _initial_speed
	_accel = 0.0
	_steer_angle = 0.0
	_pitch = 0.0
	_yaw = _road.get_start_yaw()
	# 起步放在右侧最内车道中心：四车道时中心线是双黄线，
	# 若从中心线起步会直接压线，所以按车道中心（路宽 / (2×车道数)）右移。
	var fwd := Vector3(sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var lanes := maxi(2, int(ConfigManager.get_value("road", "lanes", 2)))
	var lane_offset: float = _road.get_road_width() / float(lanes * 2)
	global_position = _road.get_start_point() + right * lane_offset + Vector3(0.0, VEHICLE_Y, 0.0)
	rotation = Vector3(0.0, -_yaw, 0.0)

func _physics_process(delta: float) -> void:
	if _road == null:
		return

	_handle_parking_input()
	_update_steering(delta)
	_update_speed(delta)
	_move(delta)
	# 边界判定必须用移动后的位置重采样：若沿用移动前的 road_info，
	# lateral 滞后一帧，极速下单帧最多穿墙约 1.9m 才被拉回。
	# sample() 带窗口化缓存，每帧多一次查询开销可忽略。
	var road_info: Dictionary = _road.sample_road(global_position)
	_resolve_boundary(delta, road_info)
	_update_surface_state(road_info)
	_update_acceleration(delta)
	speed_changed.emit(_speed)
	distance_changed.emit(_distance)

## 纵向加速度：用本物理帧速度差求得（含油门、刹车、坡度、撞护栏的全部影响），
## 让驾驶舱的 AR 提示能真实反映"正在加速/正在减速"，而不是只看按键状态。
func _update_acceleration(delta: float) -> void:
	if delta <= 0.0:
		return
	_accel = (_speed - _prev_speed) / delta
	_prev_speed = _speed
	acceleration_changed.emit(_accel)

## 地表状态推进：仅在状态切换时发信号，供轮下粒子/提示做表现
func _update_surface_state(road_info: Dictionary) -> void:
	if _surface_state == null:
		return
	var kind: int = _surface_state.kind_at(global_position, _distance)
	if kind != _last_surface_kind:
		_last_surface_kind = kind
		surface_changed.emit(kind)
		DebugLogger.log_msg("地表状态切换：%s" % ["干" if kind == 0 else ("湿" if kind == 1 else "雪")])

func _handle_parking_input() -> void:
	# 驻车制动：拉起后强减速至停止并完全锁死（油门失效）；再次按下释放
	if Input.is_action_just_pressed("parking_brake"):
		_parking = not _parking
		parking_changed.emit(_parking)
		DebugLogger.log_msg("驻车制动：%s" % ("拉起" if _parking else "释放"))

func _update_speed(delta: float) -> void:
	if _parking:
		# 驻车：大减速度刹停，停稳后锁死（不受油门/坡度影响）
		_speed = move_toward(_speed, 0.0, _brake_rate * 2.0 * delta)
		return

	var brake_input := Input.get_action_strength("brake")
	if brake_input > 0.01:
		# 刹车：可控减速度，刹停即止（不倒车）
		_speed = move_toward(_speed, 0.0, _brake_rate * brake_input * delta)
		return

	var throttle_input := Input.get_action_strength("throttle")
	if throttle_input > 0.01:
		# 油门：功率随速度提升衰减（模拟发动机功率曲线），极速受 base_speed 限制
		var speed_ratio := clampf(_speed / _base_speed, 0.0, 1.0)
		var power := _throttle_rate * (1.0 - _throttle_taper * speed_ratio)
		_speed = minf(_speed + power * throttle_input * delta, _base_speed)
	else:
		# 松开油门：无动力，仅靠惯性滑行，受滚动阻力与风阻
		var drag := _coast_drag + _coast_drag_speed_coef * _speed
		_speed = move_toward(_speed, 0.0, drag * delta)

	# 坡度重力持续作用（上坡减速、下坡助推）
	_speed = clampf(_speed - _slope_gravity * sin(_pitch) * delta, 0.0, _base_speed)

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
	# 贴墙脱困保底：BOUNDARY_HIT 且速度极低时仍保留最低转向能力，
	# 否则玩家贴墙刹停后（转向率 ∝ 速度）永远转不出车头，形成死锁
	# 抓地系数：湿（跨水）/ 雪 路面按配置缩放横摆率上限，转向变"飘"
	var grip := _surface_state.grip_at(global_position, _distance) if _surface_state != null else 1.0
	var effective_speed := _speed
	if _state == State.BOUNDARY_HIT:
		effective_speed = maxf(_speed, _low_speed_steer_floor)
	var yaw_kinematic: float = effective_speed * tan(_max_steer_angle) / _wheelbase
	var yaw_grip: float = _max_lateral_accel * grip / maxf(effective_speed, 1.0)
	_yaw += steer_ratio * minf(yaw_kinematic, yaw_grip) * delta
	steer_changed.emit(_steer_angle)

func _move(delta: float) -> void:
	var forward := Vector3(sin(_yaw), 0.0, -cos(_yaw))
	global_position += forward * _speed * delta
	_distance += _speed * delta
	# 贴合道路高程与坡度（上坡抬头 / 下坡低头）；高程采样同样用移动后的位置
	var road_info: Dictionary = _road.sample_road(global_position)
	var p: Vector3 = road_info["point"]
	var tangent: Vector3 = road_info["tangent"]
	var target_pitch := atan2(tangent.y, Vector2(tangent.x, tangent.z).length())
	_pitch = lerpf(_pitch, target_pitch, 1.0 - exp(-8.0 * delta))
	global_position.y = p.y + VEHICLE_Y
	rotation = Vector3(_pitch, -_yaw, 0.0)

func _resolve_boundary(delta: float, road_info: Dictionary) -> void:
	var lateral: float = road_info["lateral"]
	var limit: float = _road.get_road_width() * 0.5 - CAR_HALF_WIDTH - BOUNDARY_MARGIN

	if absf(lateral) > limit:
		# 护栏物理：只沿法线抵消穿透深度（normal * (lateral - limit·dir)），
		# 切向滑行分量完整保留——旧版直接传送到"最近采样点 + 法线×limit"，
		# 会把本帧切向位移一并吞掉，导致贴墙滑行无法累积、车冻结在弯道护栏处。
		# 刮蹭摩擦损失随速度降低而衰减，与油门驱动对抗——
		# 高速撞墙迅速掉速，低速蹭墙阻力小，带油门仍能缓慢挪动脱出，无死锁
		var normal: Vector3 = road_info["normal"]
		var direction := 1.0 if lateral > 0.0 else -1.0
		var penetration: float = absf(lateral) - limit
		global_position -= normal * (penetration * direction)
		rotation.y = -_yaw
		var friction: float = _wall_decel * clampf(_speed / 8.0, 0.0, 1.0)
		# 抓地系数同时削弱刮蹭摩擦：湿/雪路面护栏摩擦也更小
		friction *= _surface_state.grip_at(global_position, _distance) if _surface_state != null else 1.0
		_speed = move_toward(_speed, 0.0, friction * delta)
		if _state != State.BOUNDARY_HIT:
			_state = State.BOUNDARY_HIT
			state_changed.emit(_state)
			DebugLogger.log_msg("刮蹭护栏，摩擦减速中")
	else:
		if _state == State.BOUNDARY_HIT and absf(lateral) < limit * RECOVERY_RATIO:
			_state = State.NORMAL
			state_changed.emit(_state)
			DebugLogger.log_msg("脱离护栏")
