extends Node
## 全局音频管理器（autoload）：
## - 预加载音效表，播放一次性音效（UI 点击 / 护栏撞击），复用播放器池
## - 管理环境音循环（风 / 雨）的常驻播放与淡入淡出
## - 音频总线：Master 下挂 SFX 与 Ambient，音量分组可调
## 所有音量、开关走 config 的 audio 分组，素材缺失时打日志跳过，不报错卡死。

const SOUND_PATHS := {
	"ui_click": "res://assets/audio/ui/click_001.ogg",
	"ui_confirm": "res://assets/audio/ui/confirmation_001.ogg",
	"ui_back": "res://assets/audio/ui/back_001.ogg",
	"ui_close": "res://assets/audio/ui/close_001.ogg",
	"impact_metal_0": "res://assets/audio/impact/impactMetal_medium_000.ogg",
	"impact_metal_1": "res://assets/audio/impact/impactMetal_medium_001.ogg",
	"impact_metal_2": "res://assets/audio/impact/impactMetal_medium_002.ogg",
	"impact_metal_3": "res://assets/audio/impact/impactMetal_medium_003.ogg",
}
const AMBIENT_PATHS := {
	"wind": "res://assets/audio/ambient/wind_loop.ogg",
	"rain": "res://assets/audio/ambient/rain_loop.ogg",
}
## 一次性音效播放器池大小：护栏刮蹭可能连续触发，复用避免频繁 new/free
const POOL_SIZE := 6
## 环境音淡入淡出时长（秒）
const FADE_TIME := 1.2

var _sounds: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_index := 0
var _ambient: Dictionary = {}  # name -> AudioStreamPlayer
var _ambient_targets: Dictionary = {}  # name -> 目标音量（线性）
var _enabled := true
var _ui_volume := 0.7
## 撞击音音量：与 UI 音量解耦（撞击是瞬态，峰值天然突出，
## 与 UI 点击共用一个音量会让"调小 UI"连带把撞击调到听不见，反之亦然）
var _impact_volume := 0.34
## 撞击音变体用的独立随机流（不占全局 RNG，符合项目随机约定）
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	# 暂停菜单打开时（get_tree().paused = true）UI 音效仍要能响
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_load_config()
	_setup_buses()
	_load_sounds()
	_setup_ambient()

func _load_config() -> void:
	_enabled = bool(ConfigManager.get_value("audio", "enabled", true))
	_ui_volume = float(ConfigManager.get_value("audio", "ui_volume", 0.7))
	_impact_volume = clampf(float(ConfigManager.get_value("audio", "impact_volume", 0.34)), 0.0, 1.0)

## 建立音频总线：Master -> SFX / Ambient，各自挂音量
func _setup_buses() -> void:
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "SFX")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	if AudioServer.get_bus_index("Ambient") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Ambient")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	# 引擎专用总线：挂低通 + 均衡，把 V8 发火脉冲的高频谐波压掉、
	# 低频抬起来，听感更"低沉"，不再像快速连击的哒哒声。
	if AudioServer.get_bus_index("Engine") == -1:
		AudioServer.add_bus()
		var engine_idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(engine_idx, "Engine")
		AudioServer.set_bus_send(engine_idx, "SFX")
		_setup_engine_effects(engine_idx)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(
		float(ConfigManager.get_value("audio", "sfx_volume", 0.9))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambient"), linear_to_db(
		float(ConfigManager.get_value("audio", "ambient_volume", 0.35))))
	# 主音量以用户设置（user://settings.json，UserSettings 已先加载）为准，config 只作兜底
	AudioServer.set_bus_volume_db(master, linear_to_db(maxf(UserSettings.master_volume, 0.0001)))
	# Master 挂限幅器：只做"最后一道防削波"，正常音量下必须完全不动作。
	#
	# 为什么参数必须这样设（Godot 4.2 的 AudioEffectLimiter 是逐采样瞬时硬限幅，
	# 没有 attack/release/lookahead，一旦过载就是大面积采样被瞬间拍到 ceiling，
	# 听感就是"嘶嘶"的破音）：
	#   · makeup = ceiling_db - threshold_db：threshold 低于 ceiling 会把整体信号
	#     抬起来（旧配置 -1.0 / -0.3 = 凭空 +0.7dB），等于主动把信号推进削波区；
	#   · 软削波起始电平 = -soft_clip_db（绝对值）：旧的 2.0 意味着 -2dBFS 就开始变形。
	# 所以 threshold 必须 <= ceiling（makeup 不放大），soft_clip_db 设 0
	# （只在超过 0dBFS 时才介入）。源头电平由 audio.engine_volume 控制，
	# 让限幅器在正常行驶时始终不动作。
	var limiter := _ensure_master_limiter(master)
	var lim_cfg: Dictionary = ConfigManager.get_value("audio", "master_limiter", {})
	limiter.ceiling_db = clampf(float(lim_cfg.get("ceiling_db", -0.3)), -20.0, -0.1)
	# threshold 高于 ceiling 会让 makeup < 1（整体衰减），这里夹到不超过 ceiling
	limiter.threshold_db = minf(
		clampf(float(lim_cfg.get("threshold_db", limiter.ceiling_db)), -30.0, 0.0),
		limiter.ceiling_db)
	limiter.soft_clip_db = clampf(float(lim_cfg.get("soft_clip_db", 0.0)), 0.0, 6.0)
	limiter.soft_clip_ratio = clampf(float(lim_cfg.get("soft_clip_ratio", 10.0)), 3.0, 20.0)
	if not _enabled:
		AudioServer.set_bus_mute(master, true)

## 取（没有则新建）Master 上的限幅器：重复启动 / 热重载时不会叠第二个
func _ensure_master_limiter(bus_idx: int) -> AudioEffectLimiter:
	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		var effect := AudioServer.get_bus_effect(bus_idx, i)
		if effect is AudioEffectLimiter:
			return effect as AudioEffectLimiter
	var limiter := AudioEffectLimiter.new()
	AudioServer.add_bus_effect(bus_idx, limiter)
	return limiter

## 总线是否已挂某类效果（避免重复添加）
func _bus_has_effect(bus_idx: int, type_name: String) -> bool:
	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		var effect := AudioServer.get_bus_effect(bus_idx, i)
		if effect != null and effect.get_class() == type_name:
			return true
	return false

## 引擎音色处理：低通滤掉"哒哒"感的高频脉冲谐波，EQ 抬低频、削高频
func _setup_engine_effects(engine_idx: int) -> void:
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = float(ConfigManager.get_value("audio", "engine_lowpass_hz", 1200.0))
	lp.resonance = 0.5
	AudioServer.add_bus_effect(engine_idx, lp)
	var eq := AudioEffectEQ6.new()
	# 六个频段：32 / 100 / 320 / 1k / 3.2k / 10k Hz
	var gains: Array = ConfigManager.get_value("audio", "engine_eq_db",
		[6.0, 4.0, 1.0, -4.0, -8.0, -12.0])
	for i in range(mini(gains.size(), 6)):
		eq.set_band_gain_db(i, float(gains[i]))
	AudioServer.add_bus_effect(engine_idx, eq)

## 预加载音效：缺失的文件记日志跳过（边界保护，不 push_error 阻断）
func _load_sounds() -> void:
	for key: String in SOUND_PATHS:
		var path: String = SOUND_PATHS[key]
		if ResourceLoader.exists(path):
			_sounds[key] = load(path)
		else:
			DebugLogger.log_msg("AudioManager: 音效缺失，跳过 %s" % path)

func _setup_ambient() -> void:
	for key: String in AMBIENT_PATHS:
		var path: String = AMBIENT_PATHS[key]
		if not ResourceLoader.exists(path):
			DebugLogger.log_msg("AudioManager: 环境音缺失，跳过 %s" % path)
			continue
		var stream: AudioStream = load(path)
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		var player := AudioStreamPlayer.new()
		player.name = "Ambient_%s" % key
		player.stream = stream
		player.bus = "Ambient"
		player.volume_db = -60.0
		add_child(player)
		_ambient[key] = player
		_ambient_targets[key] = 0.0

func _process(delta: float) -> void:
	# 环境音淡入淡出：向目标线性音量推进（0 时淡出到底后停止播放省资源）
	for key: String in _ambient:
		var player: AudioStreamPlayer = _ambient[key]
		var target: float = _ambient_targets[key]
		var current := db_to_linear(player.volume_db)
		# 收敛判据比 is_equal_approx 宽：dB 往返换算有浮点误差，
		# 严格比较会让淡出到 0 的播放器每帧都被判"未收敛"、无限空转 stop()。
		if absf(current - target) < 0.0005:
			continue
		var step := delta / FADE_TIME
		current = move_toward(current, target, step)
		player.volume_db = linear_to_db(maxf(current, 0.0001))
		if current <= 0.001 and target <= 0.0:
			if player.playing:
				player.stop()
		elif current > 0.001 and not player.playing:
			player.play()

## 播放一次性音效（从池里取下一个播放器）
## group_volume：分组音量（UI 用 ui_volume，撞击用 impact_volume）
func play_sound(key: String, volume_linear := 1.0, group_volume := -1.0) -> void:
	if not _enabled or not _sounds.has(key):
		return
	if _pool.is_empty():
		for i in range(POOL_SIZE):
			var p := AudioStreamPlayer.new()
			p.name = "SfxPool_%d" % i
			p.bus = "SFX"
			add_child(p)
			_pool.append(p)
	var player: AudioStreamPlayer = _pool[_pool_index]
	_pool_index = (_pool_index + 1) % _pool.size()
	player.stream = _sounds[key]
	var group := _ui_volume if group_volume < 0.0 else group_volume
	player.volume_db = linear_to_db(maxf(volume_linear * group, 0.0001))
	player.play()

## UI 音效便捷入口：点击 / 确认 / 返回
func play_ui(kind := "click") -> void:
	play_sound("ui_" + kind)

## 护栏刮蹭音：随机挑一条金属撞击，避免每次都一样
func play_impact(strength := 1.0) -> void:
	var variant := _rng.randi() % 4
	play_sound("impact_metal_%d" % variant, clampf(strength, 0.3, 1.0), _impact_volume)

## 环境音开关：淡入到目标音量 / 淡出到 0（target 为线性音量 0~1）
func set_ambient(key: String, target_linear: float) -> void:
	if not _ambient.has(key):
		return
	_ambient_targets[key] = clampf(target_linear, 0.0, 1.0)
