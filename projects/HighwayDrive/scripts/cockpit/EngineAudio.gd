extends CockpitPart
class_name EngineAudio
## 引擎声组件：四层稳态循环按转速交叉淡化，怠速常驻，负载影响音量与音色。
##
## 为什么是四层循环而不是一段录音
## --------------------------------
## 旧实现用两段"整段连续录音"（加速→减速的一次性素材）做循环播放，
## 于是听感永远是"加速 → 减速 → 加速"，与实际驾驶状态无关 —— 因为速度变化
## 被烙在素材里，而素材在循环。
##
## 现在改为：素材只提供**稳态音色**（4 段转速层的无缝循环），
## 转速由 `EngineRpm` 根据车速 + 油门**实时生成**：
##   · 档内转速爬升 → 交叉淡化往高速层走，音高随之上升；
##   · 换挡瞬间转速回落 → 淡化退回低速层，听感是"收油—掉转速—再拉起"；
##   · 怠速层常驻（停车不熄火），松油门时转速回落、亮度降低。
## 这样"加速→减速"的听感来自**驾驶状态本身**，而不是素材循环。
##
## 分层素材（均为 CC0 稳态循环，接缝已做交叉淡化处理）：
##   engine_idle — 怠速层（基频 44Hz）
##   engine_low   — 低速层（基频 61Hz）
##   engine_mid   — 中速层（基频 65Hz）
##   engine_high  — 高速层（基频 71Hz）
##
## 只监听 CockpitCamera 转发来的速度 / 油门信号，不持有车辆引用，
## 符合"表现层只听信号"的解耦约定。
##
## 授权与来源见 assets/audio/LICENSES.md。

## 四层素材路径（下标 0=怠速，3=高速）
const LAYER_PATHS := [
	"res://assets/audio/engine/engine_idle.wav",
	"res://assets/audio/engine/engine_low.wav",
	"res://assets/audio/engine/engine_mid.wav",
	"res://assets/audio/engine/engine_high.wav",
]

## 一层引擎音播放器（节点 + 当前音量/pitch 状态）
class Layer:
	var player: AudioStreamPlayer
	var volume := 0.0
	var pitch := 1.0
	var ready := false

var _layers: Array[Layer] = []
var _rpm := EngineRpm.new()
## 最近的转速模型状态：供 HUD / 自检读取（只读，不推进模型）
var _last_state: EngineRpm.State = null
var _enabled := true
var _base_volume := 0.5
var _pitch_min := 0.94
var _pitch_max := 1.18
## 转速映射到层位置的比例：0 = 只用怠速层，1 = 只用高速层
var _rpm_to_layer := 0.82
## 怠速时的基础音量（停车不熄火，仍有怠速声）
var _idle_volume := 0.32
## 负载（油门）对音量的加成上限
var _load_volume_gain := 0.45
## 负载对音高的加成上限
var _load_pitch_gain := 0.06
## 换挡时音高的额外下压（模拟收油断扭矩）
var _shift_pitch_drop := 0.08
var _speed := 0.0
var _throttle := 0.0

func _init() -> void:
	name = "EngineAudio"

func _ready() -> void:
	_enabled = bool(ConfigManager.get_value("audio", "enabled", true))
	_base_volume = float(ConfigManager.get_value("audio", "engine_volume", 0.5))
	_pitch_min = float(ConfigManager.get_value("audio", "engine_pitch_min", 0.94))
	_pitch_max = float(ConfigManager.get_value("audio", "engine_pitch_max", 1.18))
	_rpm_to_layer = clampf(float(ConfigManager.get_value("audio", "engine_rpm_to_layer", 0.82)), 0.05, 1.0)
	_idle_volume = clampf(float(ConfigManager.get_value("audio", "engine_idle_volume", 0.32)), 0.0, 1.0)
	_load_volume_gain = clampf(float(ConfigManager.get_value("audio", "engine_load_volume_gain", 0.45)), 0.0, 1.0)
	_load_pitch_gain = clampf(float(ConfigManager.get_value("audio", "engine_load_pitch_gain", 0.06)), 0.0, 0.3)
	_shift_pitch_drop = clampf(float(ConfigManager.get_value("audio", "engine_shift_pitch_drop", 0.08)), 0.0, 0.3)
	_rpm.configure(ConfigManager.get_value("audio", "gearbox", {}))
	_rpm.reset()
	for i in range(LAYER_PATHS.size()):
		var layer := Layer.new()
		_setup_layer(layer, LAYER_PATHS[i], "EngineLayer%d" % i)
		_layers.append(layer)
	set_process(false)

## 纯音频组件，无几何体：覆盖基类的 _build() 空实现
func _build() -> void:
	pass

## 单层播放器装配：挂在自己节点下（不碰父节点），走引擎专用总线
func _setup_layer(layer: Layer, path: String, node_name: String) -> void:
	layer.player = AudioStreamPlayer.new()
	layer.player.name = node_name
	layer.player.bus = "Engine"
	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path)
		if stream is AudioStreamWAV:
			# 素材本身已是无缝循环，但 Godot 导入的默认循环点可能不对，
			# 这里显式设为整段前向循环，保证接缝与加工时一致。
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			# 帧数按真实格式算：16bit 单声道 = 字节 / 2，立体声 = 字节 / 4。
			var bytes_per_frame := 2 * (2 if stream.stereo else 1)
			stream.loop_end = stream.data.size() / bytes_per_frame
		layer.player.stream = stream
		layer.ready = true
	else:
		DebugLogger.log_msg("EngineAudio: 引擎音缺失，跳过 %s" % path)
	add_child(layer.player)

## CockpitCamera 转发的速度信号
func set_speed_reading(speed: float) -> void:
	_speed = speed
	set_process(true)

## CockpitCamera 转发的油门信号（0~1）
func set_throttle_reading(throttle: float) -> void:
	_throttle = clampf(throttle, 0.0, 1.0)
	set_process(true)

## 最近的转速模型状态（档位 / 归一化转速 / 负载）。只读，不推进模型。
func get_rpm_state() -> EngineRpm.State:
	return _last_state

## 转速模型（只读）：自检用它查档位区间 / 断油车速，不参与表现逻辑。
func get_rpm_model() -> EngineRpm:
	return _rpm

## 各层当前音量（0=怠速层，3=高速层）：自检 / 调试读取
func get_layer_volumes() -> Array[float]:
	var out: Array[float] = []
	for layer in _layers:
		out.append(layer.volume)
	return out

func _process(delta: float) -> void:
	if not _enabled or not _any_ready():
		_stop_all()
		set_process(false)
		return
	var st := _rpm.update(_speed, _throttle, delta)
	_last_state = st

	# 转速 → 层位置（0~3 的浮点索引），再做相邻两层交叉淡化
	var layer_pos := st.rpm * _rpm_to_layer * float(_layers.size() - 1)
	var lo := clampi(int(floor(layer_pos)), 0, _layers.size() - 1)
	var hi := mini(lo + 1, _layers.size() - 1)
	var blend := clampf(layer_pos - float(lo), 0.0, 1.0)

	# 音量：怠速常驻 + 转速提升 + 负载加成
	var volume := _base_volume * (_idle_volume + (1.0 - _idle_volume) * st.rpm)
	volume *= 1.0 + st.load * _load_volume_gain
	# 音高：随转速小幅上移，负载再补一点；换挡瞬间额外下压
	var pitch := lerpf(_pitch_min, _pitch_max, st.rpm) + st.load * _load_pitch_gain
	if st.shifting:
		pitch -= _shift_pitch_drop
	pitch = maxf(pitch, 0.5)

	# 交叉淡化：相邻两层各拿一部分权重
	var w_lo := 1.0 - blend
	var w_hi := blend
	_advance_layer(_layers[lo], volume * w_lo, pitch, delta)
	if hi != lo:
		_advance_layer(_layers[hi], volume * w_hi, pitch, delta)
	# 权重归零的其余层淡出
	for i in range(_layers.size()):
		if i != lo and i != hi:
			_advance_layer(_layers[i], 0.0, pitch, delta)

## 推进一层音量/pitch 并管理播放状态
func _advance_layer(layer: Layer, target_volume: float, target_pitch: float, delta: float) -> void:
	if not layer.ready or layer.player == null:
		return
	# 权重归零的层要快速退场，否则会残留上一档的音色（听感像两层混着响）
	var speed := delta * 4.0 if target_volume <= 0.002 else delta * 1.2
	layer.volume = move_toward(layer.volume, target_volume, speed)
	layer.pitch = lerpf(layer.pitch, target_pitch, 1.0 - exp(-6.0 * delta))
	layer.player.pitch_scale = layer.pitch
	layer.player.volume_db = linear_to_db(maxf(layer.volume, 0.0001))
	if layer.volume <= 0.002:
		if layer.player.playing:
			layer.player.stop()
	elif not layer.player.playing:
		layer.player.play()

## 是否有可用层
func _any_ready() -> bool:
	for layer in _layers:
		if layer.ready:
			return true
	return false

## 停止全部层
func _stop_all() -> void:
	for layer in _layers:
		if layer.player != null and layer.player.playing:
			layer.player.stop()
