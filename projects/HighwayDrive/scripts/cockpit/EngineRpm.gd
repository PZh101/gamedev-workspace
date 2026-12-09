class_name EngineRpm
extends RefCounted
## 引擎转速模型（纯函数 + 一个档位状态）：车速 + 油门 → 归一化转速 / 档位 / 负载。
##
## 为什么需要它
## ------------
## 真实引擎声的关键特征是**转速的锯齿波**：
##   档内，车速上升 → 转速线性爬升 → 逼近换挡点；
##   换挡瞬间 → 转速**回落**到低档位对应转速 → 重新爬升。
## 这个"爬升—回落—再爬升"才是真车引擎声的听感来源。
##
## 反面教材：拿一段"从加速到减速"的整段录音去循环播放，
## 听感永远是"加速 → 减速 → 加速"，因为速度变化被烙在了素材里，
## 与实际驾驶状态毫无关系。这里用模型实时生成转速，素材只提供"稳态音色"，
## 二者解耦：同一批稳态循环素材，靠模型就能演出完整的加减速听感。
##
## 转速模型：比例式（不是"档内线性插值"）
## ------------------------------------
## 转速 ∝ 车速 × 该档转速倍率，于是：
##   · 同一档内，车速翻倍转速也翻倍（与真实变速箱一致）；
##   · 升档瞬间转速只"回落一档"（例如 6800 → 4400 转），
##     **而不是掉回怠速**。旧实现用"档内线性插值到断油"，
##     换挡后转速必然塌到怠速（归一化 0.01），音量随之从 0.9 掉到 0.37，
##     听起来像发动机被熄了火 —— 那是本模型修掉的主要缺陷；
##   · 降挡瞬间转速反而"顶上去"（4400 → 6800 转），与真车一致。
##
## 换挡点的推导
## ------------
## 转速倍率 = 该档的"转速放大倍数"，索引 0 = 最高速档（倍率 1.0）。
## 各档断油车速 = 极速 / 该档倍率，于是：
##   最高速档覆盖 [极速/1.55, 极速]，1 档覆盖 [0, 极速/8.94]，
##   与真实变速箱的加速表现一致（速比按 1.55 等比递减）。
##
## 全部可调参数走 config（audio.gearbox 段），组件内部不写死数值。

## 变速箱参数（由 configure() 注入）
var _gear_count: int = 6
var _idle_rpm: float = 800.0           # 怠速转速
var _redline_rpm: float = 6800.0       # 断油转速
var _shift_down_ratio: float = 0.45    # 换挡后转速下限（占断油转速比例）：升挡后低于此值不升挡
var _shift_hysteresis: float = 0.04   # 换挡迟滞带（占极速比例），防档位在边界反复横跳
var _base_speed: float = 30.0          # 极速（m/s）
var _shift_hold_time: float = 0.15     # 换挡提示保持时长（秒）：让表现层听得出"收油—掉转速"
var _ratios: Array[float] = []         # 各档转速倍率（索引 0 = 最高速档，倍率 1.0）
var _limits: Array[float] = []         # 各档断油车速（m/s），索引 0 = 最高速档
var _rpm_scale: float = 1.0            # 基准系数：转速 = 车速 × 倍率 × 系数

## 当前档位（1 = 最高速档，_gear_count = 最低速档 / 起步档）
var _gear: int = 1
## 换挡提示剩余时间（秒）
var _shift_hold: float = 0.0

## 转速模型的输出
class State extends RefCounted:
	var rpm: float = 0.0           ## 归一化转速 0~1（0=怠速，1=断油）
	var rpm_absolute: float = 0.0  ## 绝对转速（rpm）
	var gear: int = 1              ## 当前档位（1=最高速档）
	var load: float = 0.0          ## 负载 0~1（油门决定）
	var shifting: bool = false     ## 是否处于换挡提示窗口内（表现层用：音高短暂下压）
	var shift_event: bool = false  ## 本帧刚发生换挡（逻辑层用：只 true 一帧）

## 用 config 的数值装配变速箱
func configure(cfg: Dictionary) -> void:
	_gear_count = maxi(1, int(cfg.get("gear_count", 6)))
	_idle_rpm = maxf(float(cfg.get("idle_rpm", 800.0)), 1.0)
	_redline_rpm = maxf(float(cfg.get("redline_rpm", 6800.0)), _idle_rpm + 1.0)
	_shift_down_ratio = clampf(float(cfg.get("shift_down_ratio", 0.45)), 0.05, 0.95)
	_shift_hysteresis = clampf(float(cfg.get("shift_hysteresis", 0.04)), 0.0, 0.2)
	_base_speed = maxf(float(cfg.get("base_speed", 30.0)), 1.0)
	_shift_hold_time = maxf(float(cfg.get("shift_hold_s", 0.15)), 0.0)
	var ratios: Array = cfg.get("gear_ratios", [])
	_ratios.clear()
	for r in ratios:
		_ratios.append(maxf(float(r), 0.05))
	if _ratios.is_empty():
		# 默认等比：最高速档倍率 1.0，每降一档乘 1.55（转速倍率更大 = 扭矩更强）
		var ratio := 1.0
		for i in _gear_count:
			_ratios.append(ratio)
			ratio *= 1.55
	_gear_count = mini(_gear_count, _ratios.size())
	# 排序并归一化：索引 0 = 最高速档（倍率恒为 1.0），配置书写顺序不影响结果
	_ratios.sort()
	var top := _ratios[0]
	for i in range(_ratios.size()):
		_ratios[i] = _ratios[i] / top
	_build_limits()

## 各档断油车速：极速 / 该档转速倍率（换挡前后转速按倍率等比衔接）
func _build_limits() -> void:
	_limits.clear()
	for r in _ratios:
		_limits.append(_base_speed / r)
	# 基准系数：最高速档跑满极速时正好到断油转速
	_rpm_scale = _redline_rpm / maxf(_base_speed * _ratios[0], 1.0)

## 某档位的断油车速（m/s）。gear=1 为最高速档。
func gear_speed_limit(gear: int) -> float:
	var idx := clampi(gear - 1, 0, _limits.size() - 1)
	return _limits[idx]

## 某档位的车速区间（m/s）：x = 下限，y = 上限
func gear_speed_range(gear: int) -> Vector2:
	var idx := clampi(gear - 1, 0, _limits.size() - 1)
	var hi := _limits[idx]
	var lo := 0.0 if idx >= _limits.size() - 1 else _limits[idx + 1]
	return Vector2(lo, hi)

## 推进模型（每帧调用），返回当前转速状态
func update(speed: float, throttle: float, delta: float = 1.0 / 60.0) -> State:
	var st := State.new()
	var spd := maxf(absf(speed), 0.0)
	var thr := clampf(throttle, 0.0, 1.0)

	# 选档：车速超过本档断油车速 → 升到更高档；车速跌破下一档下限 → 降挡
	# 档位序号 1 = 最高速档，其断油车速最大；序号越大（低速档）断油车速越小。
	# 因此从最低速档往高速档遍历，第一个"断油车速 >= 当前车速"的档即为目标档。
	#
	# 换挡迟滞（必须）：纯按车速定档时，车速卡在档位边界附近会让档位反复横跳
	# （加速→回落→再加速的抖动，听感像引擎在抽搐）。真实变速箱靠"升档后要
	# 继续走一段才允许降挡"来避免。所以：
	#   · 升档：车速超过本档断油车速 + 迟滞余量；
	#   · 降挡：车速跌破下一档断油车速 - 迟滞余量。
	var shifting := false
	var target := _gear
	if spd <= _base_speed:
		# 极速以内：按车速定档（带迟滞）
		var hysteresis := _base_speed * _shift_hysteresis
		for g in range(_gear_count, 0, -1):
			var limit := gear_speed_limit(g)
			# 当前已在更高档（g < _gear）时要求车速明显低于断油车速才降下来
			var need := limit + (hysteresis if g < _gear else 0.0)
			if spd <= need:
				target = g
				break
	else:
		# 超过极速（外部限速/碰撞减速等异常）：停在最高速档，不再回落到低速档
		target = 1
	if target < _gear:
		# 升档：换后转速不能低到拖挡，否则不升
		var rpm_after := _rpm_in_gear(spd, target)
		if rpm_after >= _redline_rpm * _shift_down_ratio:
			_gear = target
			shifting = true
	elif target > _gear:
		# 降挡：换后转速不能超过断油转速，否则不降（保护性迟滞）
		var rpm_after := _rpm_in_gear(spd, target)
		if rpm_after <= _redline_rpm:
			_gear = target
			shifting = true
	_gear = clampi(_gear, 1, _gear_count)

	# 档内转速：比例式（转速 ∝ 车速 × 该档倍率），换挡时自然"回落一档"
	var rpm := _rpm_in_gear(spd, _gear)
	# 油门影响：不给油时转速被拉回怠速附近（怠速控制 / 发动机制动）
	rpm = lerpf(rpm, _idle_rpm, (1.0 - thr) * 0.35)
	# 发动机不会转得比怠速还慢
	rpm = maxf(rpm, _idle_rpm)

	st.rpm_absolute = rpm
	st.rpm = clampf((rpm - _idle_rpm) / maxf(_redline_rpm - _idle_rpm, 1.0), 0.0, 1.0)
	st.gear = _gear
	st.load = thr
	st.shift_event = shifting
	if shifting:
		_shift_hold = _shift_hold_time
	else:
		_shift_hold = maxf(_shift_hold - delta, 0.0)
	st.shifting = _shift_hold > 0.0
	return st

## 某档位下、某车速对应的转速（rpm）
## 比例式：转速 = 车速 × 基准系数 × 该档转速倍率。
## 于是换挡瞬间转速只是按速比回落一档（6800 → 4400），不会塌回怠速。
func _rpm_in_gear(speed: float, gear: int) -> float:
	var idx := clampi(gear - 1, 0, _ratios.size() - 1)
	return maxf(speed, 0.0) * _rpm_scale * _ratios[idx]

## 复位（重新开始一局时调用，避免档位残留）
func reset() -> void:
	_gear = _gear_count
	_shift_hold = 0.0
