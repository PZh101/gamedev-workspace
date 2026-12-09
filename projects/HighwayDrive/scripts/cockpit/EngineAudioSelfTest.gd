class_name EngineAudioSelfTest
extends Node
## 引擎声自检（仅 --engine-audio-shot 启用）：真实场景里采样引擎声分层，验证结论。
##
## ## 职责边界
## 只做「采样 / 打印」两件事：不改引擎声的行为，也不改车辆物理。
## 转速由 EngineRpm 依据车速与油门实时生成，音量分配由 EngineAudio 做交叉淡化，
## 本脚本只是把这条链路的实际结果打印出来，供无人值守验收。
##
## ## 为什么必须在真实场景里跑
## 引擎音的完整链路是：
##   VehicleController（油门/车速）→ Main（转发）→ CockpitCamera（转发）
##   → EngineAudio（分层交叉淡化）
## 任何一环没接上，孤立测组件都验不出来 —— 所以这里用真实场景 + 真实输入，
## 直接读 EngineAudio 各层的实际音量。
##
## ## 判据（对应四段真实驾驶工况）
##   ENGINE_AUDIO_IDLE    停车怠速：车速≈0、只有怠速层有声、其余层静音、总量不为 0
##                        （停车不熄火）
##   ENGINE_AUDIO_ACCEL   全油门加速：车速显著提升、转速拉到高位，且途中真的换挡
##   ENGINE_AUDIO_SHIFT   每次换挡：转速"回落一档"而不是塌回怠速
##                        （≥0.35 归一化）—— 这一条是老 bug 的回归防线
##   ENGINE_AUDIO_CRUISE  匀速巡航：车速稳定、档位不变、总音量稳定
##                        （没有素材式的"加速→减速"起伏）
##   ENGINE_AUDIO_DECEL   松油门滑行：转速总体回落
##   ENGINE_AUDIO_VERDICT 上述各项全部成立才 PASS
##
## 自检开始会清空交通车辆：追尾会瞬间改写车速，匀速巡航的测量必须无干扰。

## 采样间隔（秒）
const SAMPLE_INTERVAL := 0.1
## 怠速采样次数
const IDLE_COUNT := 6
## 加速采样次数（约 4.5 秒）
const ACCEL_COUNT := 45
## 巡航采样次数（约 3 秒）
const CRUISE_COUNT := 30
## 减速采样次数（约 3 秒）
const DECEL_COUNT := 30
## 巡航稳态判定前丢弃的采样数（等油门控制器收敛）
const CRUISE_SETTLE := 10
## 巡航比例修正增益（油门/每米每秒车速误差）
const CRUISE_GAIN := 0.08
## 加速：车速必须显著提升（m/s）
const ACCEL_MIN_SPEED_GAIN := 15.0
## 加速：转速必须拉到高位（归一化）
const ACCEL_MIN_RPM := 0.85
## 换挡后转速下限（归一化）：低于此值说明"塌回怠速"，是回归 bug
const SHIFT_MIN_RPM := 0.35
## 巡航：车速允许的最大波动（m/s）
const CRUISE_MAX_SPEED_RANGE := 3.0
## 巡航：总音量允许的最大漂移与波动
const CRUISE_MAX_VOL_DRIFT := 0.05
const CRUISE_MAX_VOL_RANGE := 0.12
## 巡航：横向偏移上限（m）—— 撞上护栏会瞬间改写车速，必须保证车留在路面内
const CRUISE_MAX_LATERAL := 4.5
## 减速：转速首尾回落的最小幅度（归一化）
const DECEL_MIN_FALL := 0.08
## 减速阶段的刹车开度（轻踩，让滑行减速更明显）
const DECEL_BRAKE := 0.2
## 减速阶段车速低于该值就松刹车（避免停稳后进倒车）
const DECEL_BRAKE_RELEASE := 4.0
## 减速阶段距下档临界点的安全余量（m）：低于它就松刹车，避免降挡让转速反弹
const DECEL_GEAR_GUARD := 4.0
## 自动循迹：前视距离（m）
const LOOKAHEAD_M := 80.0
## 自动循迹：航向误差增益
const STEER_GAIN := 1.0
## 自动循迹：转向开度上限
const STEER_MAX := 0.4
## 自动循迹生效的最低车速（m/s）：静止时转向无意义
const STEER_MIN_SPEED := 3.0
## 进度日志路径：stdout 重定向时是块缓冲，进程被超时杀掉会丢掉尾部输出，
## 写文件并 flush 才能定位自检卡在哪一步。
const PROGRESS_PATH := "res://_selftest_progress.log"
## 看门狗：超过该秒数仍未跑完就强制出结论并退出（防止无人值守时挂死）
const WATCHDOG_S := 90.0

var _vehicle: Node3D
var _audio: EngineAudio
var _road: Node3D
var _traffic: TrafficSystem
## 怠速采样：总音量 + 车速
var _idle_vol: Array[float] = []
var _idle_speed: Array[float] = []
## 怠速期各层音量快照（判据用）
var _idle_layers: Array[float] = []
## 加速采样：归一化转速 / 档位 / 总音量 / 车速
var _accel_rpm: Array[float] = []
var _accel_gear: Array[int] = []
var _accel_vol: Array[float] = []
var _accel_speed: Array[float] = []
## 换挡事件记录（"档位 转速前→转速后"）
var _shift_log: Array[String] = []
## 巡航采样：总音量 / 车速 / 档位 / 横向偏移
var _cruise_vol: Array[float] = []
var _cruise_speed: Array[float] = []
var _cruise_gear: Array[int] = []
var _cruise_lateral: Array[float] = []
## 减速采样：归一化转速
var _decel_rpm: Array[float] = []

func setup(vehicle: Node3D, audio: EngineAudio, road: Node3D = null,
		traffic: TrafficSystem = null) -> void:
	_vehicle = vehicle
	_audio = audio
	_road = road
	_traffic = traffic

## 启动自检流程（协程）：跑完打印结果后退出游戏
func run() -> void:
	if _vehicle == null or _audio == null:
		print("ENGINE_AUDIO_VERDICT FAIL 缺少车辆或引擎音组件")
		get_tree().quit()
		return
	_progress("start")
	# 清场：追尾会瞬间改写车速，让"匀速巡航"的测量失真 —— 自检要一段干净直线
	if _traffic != null:
		_traffic.disable()
		_progress("traffic disabled count=%d" % _traffic.get_vehicle_count())
	await get_tree().create_timer(0.5).timeout

	# 阶段 1：怠速（先刹停，再松开油门）—— 停车不熄火，怠速层应持续有声
	await _brake_to_stop()
	for i in range(IDLE_COUNT):
		await _sample_idle()
	_progress("idle done v=%s" % str(_idle_speed))

	# 阶段 2：全油门加速
	Input.action_press("throttle", 1.0)
	for i in range(ACCEL_COUNT):
		await _sample_accel()
		if i % 10 == 0:
			_progress("accel %d v=%.1f rpm=%.2f thr=%.2f brk=%.2f" % [
				i, _vehicle.get_speed(), _accel_rpm[_accel_rpm.size() - 1],
				Input.get_action_strength("throttle"), Input.get_action_strength("brake")])
	Input.action_release("throttle")

	# 阶段 3：巡航（油门控制器维持车速，验证"平稳"而非"加速→减速"起伏）
	var cruise_target := _pick_cruise_target()
	_progress("cruise target=%.1f" % cruise_target)
	for i in range(CRUISE_COUNT):
		await _sample_cruise(cruise_target)
		if i % 10 == 0:
			_progress("cruise %d v=%.1f vol=%.3f thr=%.3f brk=%.3f hit=%s lat=%.2f gear=%d" % [
				i, _vehicle.get_speed(), _total_volume(),
				Input.get_action_strength("throttle"),
				Input.get_action_strength("brake"),
				_vehicle.is_boundary_hit(), _lateral(),
				_rpm_state().gear])

	# 阶段 4：松油门滑行
	Input.action_release("throttle")
	for i in range(DECEL_COUNT):
		await _sample_decel()
		if i % 10 == 0:
			_progress("decel %d v=%.1f rpm=%.2f" % [
				i, _vehicle.get_speed(), _decel_rpm[_decel_rpm.size() - 1]])

	_progress("report")
	_report()
	get_tree().quit()

## 看门狗：超时强制出结论并退出，避免无人值守时挂死
## 用挂钟时间（--fixed-fps 下游戏时间与真实时间不同步）
func _process(_delta: float) -> void:
	var elapsed := float(Time.get_ticks_msec()) / 1000.0
	if elapsed > WATCHDOG_S:
		_progress("watchdog timeout after %.1fs" % elapsed)
		print("ENGINE_AUDIO_VERDICT FAIL 看门狗超时")
		get_tree().quit()
		return
	_auto_steer()

## 自动循迹：自检不踩方向盘，车会一路偏出路面撞上护栏，
## 护栏摩擦会瞬间改写车速，让"匀速巡航"的测量彻底失真。
## 这里按"路面切线 + 横向偏移"算一个转向开度，把车带回路中间。
func _auto_steer() -> void:
	if _road == null or _vehicle == null:
		return
	var speed: float = float(_vehicle.get_speed())
	if absf(speed) < STEER_MIN_SPEED:
		return
	var info: Dictionary = _road.sample_road(_vehicle.global_position)
	var tangent: Vector3 = info["tangent"]
	var lateral: float = info["lateral"]
	# 路面切线的航向（与车辆 forward=(sin(yaw),0,-cos(yaw)) 同一约定）
	var tangent_yaw := atan2(tangent.x, -tangent.z)
	# 横向偏移修正：车在右侧（lateral>0）就往左打
	var target_yaw := tangent_yaw - atan2(lateral, LOOKAHEAD_M)
	var car_yaw := -_vehicle.global_rotation.y
	var err := wrapf(target_yaw - car_yaw, -PI, PI)
	var steer := clampf(err * STEER_GAIN, -STEER_MAX, STEER_MAX)
	if steer >= 0.0:
		_set_action_strength("steer_right", steer)
		Input.action_release("steer_left")
	else:
		_set_action_strength("steer_left", -steer)
		Input.action_release("steer_right")

## 进度日志：同时写 stdout 与文件（写文件会 flush，被强杀也不丢）
func _progress(msg: String) -> void:
	print("EA_PROGRESS %s" % msg)
	var file := FileAccess.open(PROGRESS_PATH, FileAccess.READ_WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_line("[%d] %s" % [Time.get_ticks_msec(), msg])
	file.flush()
	file.close()

## 采样一帧：等一小段时间后再读音量（让 _process 推进淡入淡出）
func _wait_sample() -> void:
	await get_tree().create_timer(SAMPLE_INTERVAL).timeout

## 刹停：逐帧盯车速，停稳即松刹车（多踩一帧就会进倒车）
func _brake_to_stop() -> void:
	Input.action_press("brake", 1.0)
	for i in range(180):
		await get_tree().process_frame
		if _vehicle.get_speed() <= 0.05:
			break
	Input.action_release("brake")
	await _wait_sample()

## 巡航目标车速：取当前档位区间的中段，避开换挡点，确保巡航期不换挡
func _pick_cruise_target() -> float:
	var speed: float = float(_vehicle.get_speed())
	var model := _audio.get_rpm_model()
	if model == null:
		return maxf(speed, 10.0)
	var state := _audio.get_rpm_state()
	if state == null:
		return maxf(speed, 10.0)
	var band := model.gear_speed_range(state.gear)
	var margin := (band.y - band.x) * 0.2
	var target := clampf(speed, band.x + margin, band.y - margin)
	return maxf(target, 10.0)

## 巡航油门：前馈（抵消滚阻风阻）+ 比例修正，把车速稳在目标值
func _cruise_throttle(target: float, speed: float) -> float:
	var vehicle_cfg: Dictionary = ConfigManager.get_section("vehicle", {})
	var drag := float(vehicle_cfg.get("coast_drag", 0.6))
	var drag_coef := float(vehicle_cfg.get("coast_drag_speed_coef", 0.015))
	var base := maxf(float(vehicle_cfg.get("base_speed", 50.0)), 1.0)
	var shop: Dictionary = ConfigManager.get_section("tuning_shop", {})
	var engines: Dictionary = shop.get("engines", {})
	var equipped: Dictionary = shop.get("equipped", {})
	var engine: Dictionary = engines.get(str(equipped.get("engine", "stock")), {})
	var rate := float(engine.get("throttle_rate", 12.0))
	var taper := float(engine.get("throttle_taper", 0.85))
	var power := maxf(rate * (1.0 - taper * clampf(speed / base, 0.0, 1.0)), 0.5)
	var feed_forward := (drag + drag_coef * speed) / power
	return clampf(feed_forward + (target - speed) * CRUISE_GAIN, 0.0, 1.0)

func _sample_idle() -> void:
	await _wait_sample()
	_idle_vol.append(_total_volume())
	_idle_speed.append(float(_vehicle.get_speed()))
	# 怠速期各层音量快照：判据必须用怠速当时的层音量，
	# 不能用报告时刻的（那时车已经在减速，层音量是高速档）
	_idle_layers = _layer_volumes()

func _sample_accel() -> void:
	await _wait_sample()
	var st := _rpm_state()
	# 换挡检测按"档位序号变小"（升到更高档）判定：
	# 采样间隔 0.1s 会错过只持续一帧的 shift_event，从档位序列反推更可靠
	if not _accel_gear.is_empty() and st.gear < _accel_gear[_accel_gear.size() - 1]:
		var prev_rpm: float = _accel_rpm[_accel_rpm.size() - 1] if not _accel_rpm.is_empty() else 0.0
		_shift_log.append("g%d→g%d %.3f→%.3f" % [
			_accel_gear[_accel_gear.size() - 1], st.gear, prev_rpm, st.rpm])
	_accel_rpm.append(st.rpm)
	_accel_gear.append(st.gear)
	_accel_vol.append(_total_volume())
	_accel_speed.append(float(_vehicle.get_speed()))

func _sample_cruise(target: float) -> void:
	var speed: float = float(_vehicle.get_speed())
	_set_action_strength("throttle", _cruise_throttle(target, speed))
	await _wait_sample()
	var st := _rpm_state()
	_cruise_vol.append(_total_volume())
	_cruise_speed.append(float(_vehicle.get_speed()))
	_cruise_gear.append(st.gear)
	_cruise_lateral.append(_lateral())

func _sample_decel() -> void:
	# 轻踩刹车让转速回落更明显。降挡会让转速反弹（真车也是这样），
	# 所以接近下档临界点就松刹车，保证减速段始终在同一档内、转速单调回落。
	var speed: float = float(_vehicle.get_speed())
	var model := _audio.get_rpm_model()
	var st := _rpm_state()
	var keep_gear := true
	if model != null and st.gear > 1:
		var band := model.gear_speed_range(st.gear)
		keep_gear = speed > band.x + DECEL_GEAR_GUARD
	if keep_gear and speed > DECEL_BRAKE_RELEASE:
		_set_action_strength("brake", DECEL_BRAKE)
	else:
		Input.action_release("brake")
	await _wait_sample()
	_decel_rpm.append(_rpm_state().rpm)

## 写入动作开度：Godot 在"从未按下 → 按下"这一帧会把开度强制抬到 1.0，
## 所以连按两次 —— 第一次建立按下状态，第二次写入真实开度。
func _set_action_strength(action: StringName, strength: float) -> void:
	Input.action_press(action, 1.0)
	Input.action_press(action, maxf(strength, 0.001))

## 当前横向偏移（m）：正数表示偏在路面右侧
func _lateral() -> float:
	if _road == null or _vehicle == null:
		return 0.0
	return float(_road.sample_road(_vehicle.global_position)["lateral"])

## 引擎声组件当前的转速模型状态（不推进模型，只读最近一帧的结果）
func _rpm_state() -> EngineRpm.State:
	if _audio == null:
		return EngineRpm.State.new()
	var st := _audio.get_rpm_state()
	if st == null:
		return EngineRpm.State.new()
	return st

## 四层音量之和
func _total_volume() -> float:
	var s := 0.0
	for v in _layer_volumes():
		s += v
	return s

## 各层音量
func _layer_volumes() -> Array[float]:
	if _audio == null:
		return [] as Array[float]
	return _audio.get_layer_volumes()

## 区间均值
func _mean(arr: Array[float], from: int, to: int) -> float:
	if arr.is_empty():
		return 0.0
	var a := clampi(from, 0, arr.size() - 1)
	var b := clampi(to, a, arr.size() - 1)
	var s := 0.0
	for i in range(a, b + 1):
		s += arr[i]
	return s / float(b - a + 1)

## 区间极值
func _span(arr: Array[float], from: int, to: int) -> float:
	if arr.is_empty():
		return 0.0
	var a := clampi(from, 0, arr.size() - 1)
	var b := clampi(to, a, arr.size() - 1)
	var lo := arr[a]
	var hi := arr[a]
	for i in range(a, b + 1):
		lo = minf(lo, arr[i])
		hi = maxf(hi, arr[i])
	return hi - lo

## 区间内绝对值最大
func _max_abs(arr: Array[float], from: int, to: int) -> float:
	if arr.is_empty():
		return 0.0
	var a := clampi(from, 0, arr.size() - 1)
	var b := clampi(to, a, arr.size() - 1)
	var m := 0.0
	for i in range(a, b + 1):
		m = maxf(m, absf(arr[i]))
	return m

func _fmt(vols: Array[float]) -> String:
	var parts: Array[String] = []
	for v in vols:
		parts.append("%.3f" % v)
	return "[" + ", ".join(parts) + "]"

func _report() -> void:
	print("ENGINE_AUDIO_IDLE total=%.4f layers=%s speed=%s" % [
		_idle_vol[_idle_vol.size() - 1] if not _idle_vol.is_empty() else 0.0,
		_fmt(_idle_layers), _fmt(_idle_speed)])
	print("ENGINE_AUDIO_ACCEL rpm=%.3f..%.3f speed=%.1f..%.1f gears=%s" % [
		_accel_rpm[0] if not _accel_rpm.is_empty() else 0.0,
		_accel_rpm[_accel_rpm.size() - 1] if not _accel_rpm.is_empty() else 0.0,
		_accel_speed[0] if not _accel_speed.is_empty() else 0.0,
		_accel_speed[_accel_speed.size() - 1] if not _accel_speed.is_empty() else 0.0,
		str(_accel_gear)])
	print("ENGINE_AUDIO_SHIFT events=%d %s" % [_shift_log.size(), " ".join(_shift_log)])
	print("ENGINE_AUDIO_CRUISE vol=%.4f..%.4f speed=%s lateral=%s gear=%s" % [
		_cruise_vol[0] if not _cruise_vol.is_empty() else 0.0,
		_cruise_vol[_cruise_vol.size() - 1] if not _cruise_vol.is_empty() else 0.0,
		_fmt(_cruise_speed), _fmt(_cruise_lateral), str(_cruise_gear)])
	print("ENGINE_AUDIO_DECEL rpm=%.3f..%.3f" % [
		_decel_rpm[0] if not _decel_rpm.is_empty() else 0.0,
		_decel_rpm[_decel_rpm.size() - 1] if not _decel_rpm.is_empty() else 0.0])

	# 怠速：车速≈0、总量不为 0（停车不熄火）、只有最底层有声音
	var idle_ok := not _idle_vol.is_empty() and _idle_vol[_idle_vol.size() - 1] > 0.005
	if not _idle_speed.is_empty() and absf(_idle_speed[_idle_speed.size() - 1]) > 0.5:
		idle_ok = false
	# 用怠速期快照判层音量（报告时刻车已在减速，层音量会变）
	var idle_layers := _idle_layers
	if idle_layers.size() == 4:
		for i in range(1, 4):
			if idle_layers[i] > 0.02:
				idle_ok = false
	else:
		idle_ok = false

	# 加速：车速显著提升 + 转速被拉到高位
	# （不能用"后段均值 > 前段均值"判定：转速本来就是锯齿，换挡处必然回落）
	var speed_gain := 0.0
	if not _accel_speed.is_empty():
		speed_gain = _accel_speed[_accel_speed.size() - 1] - _accel_speed[0]
	var max_rpm := 0.0
	for r in _accel_rpm:
		max_rpm = maxf(max_rpm, r)
	var accel_ok := speed_gain >= ACCEL_MIN_SPEED_GAIN and max_rpm >= ACCEL_MIN_RPM

	# 换挡：确实发生过，且换挡后转速只"回落一档"，没有塌回怠速
	var shift_ok := _shift_log.size() >= 1
	for entry in _shift_log:
		var parts := entry.split(" ")
		if parts.size() < 2:
			shift_ok = false
			continue
		var pair := str(parts[1]).split("→")
		if pair.size() < 2:
			shift_ok = false
			continue
		var before_text := str(pair[0])
		var after_text := str(pair[1])
		if not before_text.is_valid_float() or not after_text.is_valid_float():
			shift_ok = false
			continue
		var before := float(before_text)
		var after := float(after_text)
		# 必须真的回落（锯齿），且不得塌回怠速（老 bug 的回归防线）
		if after >= before or after < SHIFT_MIN_RPM:
			shift_ok = false

	# 巡航：车速稳定、档位不变、总音量稳定（跳过控制器收敛段）
	var cruise_from := mini(CRUISE_SETTLE, maxi(0, _cruise_vol.size() - 1))
	var cruise_ok := not _cruise_vol.is_empty()
	if cruise_ok:
		cruise_ok = _span(_cruise_speed, cruise_from, _cruise_speed.size() - 1) <= CRUISE_MAX_SPEED_RANGE
		var gear_changed := false
		for i in range(cruise_from, _cruise_gear.size()):
			if _cruise_gear[i] != _cruise_gear[cruise_from]:
				gear_changed = true
		if gear_changed:
			cruise_ok = false
		var head := _mean(_cruise_vol, cruise_from, cruise_from + (_cruise_vol.size() - cruise_from) / 3 - 1)
		var tail := _mean(_cruise_vol, _cruise_vol.size() * 2 / 3, _cruise_vol.size() - 1)
		if absf(tail - head) > CRUISE_MAX_VOL_DRIFT:
			cruise_ok = false
		if _span(_cruise_vol, cruise_from, _cruise_vol.size() - 1) > CRUISE_MAX_VOL_RANGE:
			cruise_ok = false
		# 横向偏移必须留在路面内：撞护栏的摩擦会让车速瞬间失真
		if _max_abs(_cruise_lateral, cruise_from, _cruise_lateral.size() - 1) > CRUISE_MAX_LATERAL:
			cruise_ok = false

	# 减速：转速首尾回落（降挡保护保证全程同档，所以首尾比较可靠）
	var decel_ok := false
	if not _decel_rpm.is_empty():
		decel_ok = (_decel_rpm[0] - _decel_rpm[_decel_rpm.size() - 1]) >= DECEL_MIN_FALL

	print("ENGINE_AUDIO_VERDICT %s idle=%s accel=%s shift=%s cruise=%s decel=%s" % [
		"OK" if (idle_ok and accel_ok and shift_ok and cruise_ok and decel_ok) else "FAIL",
		idle_ok, accel_ok, shift_ok, cruise_ok, decel_ok])
