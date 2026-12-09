extends CockpitPart
class_name EngineAudio
## 引擎声组件：双层常驻循环播放器，监听车速信号做低速/高速交叉淡入淡出。
## 只监听 CockpitCamera 转发来的速度信号，不持有车辆引用、不读车辆状态，
## 符合"表现层只听信号"的解耦约定。静止时两层都淡出静音，起步淡入。
##
## 两层素材：
##   低速层 engine_daily  — 日常汽车引擎录音（22.05kHz 单声道 → 44.1kHz）
##   高速层 engine_v8_idle — V8 轰鸣录音（44.1kHz 立体声）
## 速度比跨过 engine_crossfade_ratio 时两层音量交换，pitch 同向升高。
## 任一层素材缺失只跳过该层，另一层照常工作。

## 素材来源：爱给网提供的两段引擎音效 MP4（已提取 AAC 音轨转 16bit PCM WAV 并裁掉尾部静音）
## 授权说明见 assets/audio/LICENSES.md
const LOW_STREAM_PATH := "res://assets/audio/engine/engine_daily.wav"
const HIGH_STREAM_PATH := "res://assets/audio/engine/engine_v8_idle.wav"

## 一层引擎音播放器（节点 + 当前音量/pitch 状态）
class Layer:
	var player: AudioStreamPlayer
	var volume := 0.0
	var pitch := 1.0
	var ready := false

var _low := Layer.new()
var _high := Layer.new()
var _enabled := true
var _base_volume := 0.5
var _pitch_min := 0.8
var _pitch_max := 2.0
## 交叉淡入淡出中心：速度比低于它低速层为主，高于它 V8 层为主
var _crossfade_ratio := 0.55
## 速度映射参考值（m/s）：取车辆 base_speed，让音调/音量覆盖整个可用速度区间
var _speed_ref := 113.9
var _current_speed := 0.0

func _init() -> void:
	name = "EngineAudio"

func _ready() -> void:
	_enabled = bool(ConfigManager.get_value("audio", "enabled", true))
	_base_volume = float(ConfigManager.get_value("audio", "engine_volume", 0.5))
	_pitch_min = float(ConfigManager.get_value("audio", "engine_pitch_min", 0.8))
	_pitch_max = float(ConfigManager.get_value("audio", "engine_pitch_max", 2.0))
	_crossfade_ratio = clampf(
		float(ConfigManager.get_value("audio", "engine_crossfade_ratio", 0.55)), 0.0, 1.0)
	_speed_ref = maxf(float(ConfigManager.get_value("vehicle", "base_speed", 30.0)), 1.0)
	_setup_layer(_low, LOW_STREAM_PATH, "EngineLow")
	_setup_layer(_high, HIGH_STREAM_PATH, "EngineHigh")
	set_process(false)

## 纯音频组件，无几何体：覆盖基类的 _build() 空实现，避免"未实现 _build()"报错
func _build() -> void:
	pass

## 单层播放器装配：挂在自己节点下（不碰父节点），走引擎专用总线
func _setup_layer(layer: Layer, path: String, node_name: String) -> void:
	layer.player = AudioStreamPlayer.new()
	layer.player.name = node_name
	# 走引擎专用总线（低通 + 低频 EQ），与普通 SFX 分开处理音色
	layer.player.bus = "Engine"
	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path)
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			# 帧数按真实格式算：16bit 单声道 = 字节 / 2，立体声 = 字节 / 4。
			# 之前按立体声硬算导致循环点错一半，每圈接缝处硬切波形 → 哒哒哒的爆音。
			var bytes_per_frame := 2 * (2 if stream.stereo else 1)
			stream.loop_end = stream.data.size() / bytes_per_frame
		layer.player.stream = stream
		layer.ready = true
	else:
		DebugLogger.log_msg("EngineAudio: 引擎音缺失，跳过 %s" % path)
	add_child(layer.player)

## CockpitCamera 转发的速度信号（speed_changed）
func set_speed_reading(speed: float) -> void:
	_current_speed = speed
	set_process(true)

func _process(delta: float) -> void:
	if not _enabled or (not _low.ready and not _high.ready):
		_stop_all()
		set_process(false)
		return
	var speed_ratio := clampf(absf(_current_speed) / _speed_ref, 0.0, 1.0)
	# 总体音量：静止时淡出到 0，起步后随速度上升
	var target_volume := _base_volume * clampf(speed_ratio * 4.0, 0.0, 1.0)
	var target_pitch := lerpf(_pitch_min, _pitch_max, speed_ratio)
	# 交叉权重：以 _crossfade_ratio 为中心，半宽 0.2 内平滑过渡
	var t := clampf((speed_ratio - _crossfade_ratio) / 0.2 + 0.5, 0.0, 1.0)
	_advance_layer(_low, target_volume * (1.0 - t), target_pitch, delta)
	_advance_layer(_high, target_volume * t, target_pitch, delta)
	if is_equal_approx(_low.volume, target_volume * (1.0 - t)) \
			and is_equal_approx(_high.volume, target_volume * t) \
			and is_equal_approx(_low.pitch, target_pitch) \
			and is_equal_approx(_high.pitch, target_pitch):
		set_process(false)  # 稳定后停止逐帧处理，等下一次速度信号唤醒

## 推进一层音量/pitch 并管理播放状态
func _advance_layer(layer: Layer, target_volume: float, target_pitch: float, delta: float) -> void:
	if not layer.ready or layer.player == null:
		return
	layer.volume = move_toward(layer.volume, target_volume, delta * 0.8)
	layer.pitch = lerpf(layer.pitch, target_pitch, 1.0 - exp(-3.0 * delta))
	layer.player.pitch_scale = layer.pitch
	layer.player.volume_db = linear_to_db(maxf(layer.volume, 0.0001))
	if layer.volume <= 0.001:
		if layer.player.playing:
			layer.player.stop()
	elif not layer.player.playing:
		layer.player.play()

func _stop_all() -> void:
	for layer: Layer in [_low, _high]:
		if layer.player != null and layer.player.playing:
			layer.player.stop()
