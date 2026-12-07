extends CockpitPart
class_name EngineAudio
## 引擎声组件：常驻循环播放器，监听车速信号映射音量与 pitch_scale。
## 只监听 CockpitCamera 转发来的速度信号，不持有车辆引用、不读车辆状态，
## 符合"表现层只听信号"的解耦约定。静止时淡出静音，起步淡入。

## 引擎循环素材（CC0）：肌肉车 V8 怠速录音，已做无缝循环接缝与响度压缩
## 来源与授权见 assets/audio/LICENSES.md；旧赛车引擎循环仅作备选保留
const STREAM_PATH := "res://assets/audio/engine/engine_v8_idle.wav"

var _player: AudioStreamPlayer
var _enabled := true
var _base_volume := 0.5
var _pitch_min := 0.8
var _pitch_max := 2.0
## 速度映射参考值（m/s）：取车辆 base_speed，让音调/音量覆盖整个可用速度区间。
## 写死 30 时半速不到就拉满，高速段引擎声完全不变。
var _speed_ref := 113.9
var _current_speed := 0.0
var _current_volume := 0.0

func _init() -> void:
	name = "EngineAudio"

func _ready() -> void:
	_enabled = bool(ConfigManager.get_value("audio", "enabled", true))
	_base_volume = float(ConfigManager.get_value("audio", "engine_volume", 0.5))
	_pitch_min = float(ConfigManager.get_value("audio", "engine_pitch_min", 0.8))
	_pitch_max = float(ConfigManager.get_value("audio", "engine_pitch_max", 2.0))
	_speed_ref = maxf(float(ConfigManager.get_value("vehicle", "base_speed", 30.0)), 1.0)
	_setup_player()
	set_process(false)

## 纯音频组件，无几何体：覆盖基类的 _build() 空实现，避免"未实现 _build()"报错
func _build() -> void:
	pass

## 引擎循环播放器：挂在自己节点下（不碰父节点），常驻播放
func _setup_player() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "EngineLoop"
	# 走引擎专用总线（低通 + 低频 EQ），与普通 SFX 分开处理音色
	_player.bus = "Engine"
	if ResourceLoader.exists(STREAM_PATH):
		var stream: AudioStream = load(STREAM_PATH)
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			# 帧数按真实格式算：16bit 单声道 = 字节 / 2，立体声 = 字节 / 4。
			# 之前按立体声硬算导致循环点错一半，每圈接缝处硬切波形 → 哒哒哒的爆音。
			var bytes_per_frame := 2 * (2 if stream.stereo else 1)
			stream.loop_end = stream.data.size() / bytes_per_frame
		_player.stream = stream
	else:
		DebugLogger.log_msg("EngineAudio: 引擎音缺失，跳过 %s" % STREAM_PATH)
	add_child(_player)

## CockpitCamera 转发的速度信号（speed_changed）
func set_speed_reading(speed: float) -> void:
	_current_speed = speed
	set_process(true)

func _process(delta: float) -> void:
	if _player == null or _player.stream == null:
		set_process(false)
		return
	if not _enabled:
		_player.stop()
		set_process(false)
		return
	var speed_ratio := clampf(absf(_current_speed) / _speed_ref, 0.0, 1.0)
	# 目标音量：静止时淡出到 0，起步后随速度上升；pitch 随速度从低到高
	var target_volume := _base_volume * clampf(speed_ratio * 4.0, 0.0, 1.0)
	var target_pitch := lerpf(_pitch_min, _pitch_max, speed_ratio)
	_current_volume = move_toward(_current_volume, target_volume, delta * 0.8)
	_player.pitch_scale = lerpf(_player.pitch_scale, target_pitch, 1.0 - exp(-3.0 * delta))
	_player.volume_db = linear_to_db(maxf(_current_volume, 0.0001))
	if _current_volume <= 0.001:
		if _player.playing:
			_player.stop()
	elif not _player.playing:
		_player.play()
	if is_equal_approx(_current_volume, target_volume) and is_equal_approx(_player.pitch_scale, target_pitch):
		set_process(false)  # 稳定后停止逐帧处理，等下一次速度信号唤醒
