class_name VehicleDamage
extends Node
## 车损逻辑（纯状态机，不碰 UI / 特效）。
##
## ## 规则
##   1) 撞击：刚进入护栏刮蹭态时按撞上瞬间车速扣一次健康度
##      （impact_damage_per_mps·|v|）；
##   2) 持续刮蹭：贴着护栏期间每物理帧再按当前车速扣
##      （scrape_damage_per_mps·|v|·dt）。
##   车速越快扣得越多，低于 min_speed 的轻微蹭墙不扣血。
##   健康度归零发出 destroyed，由 Main 弹出游戏结束层。
##
## ## 边界条件
##   · 健康度夹在 [0, max_health]，不会为负；
##   · destroyed 只发一次；死亡后 update() / on_impact() 直接返回；
##   · 只在撞击或刮蹭态扣血，正常行驶不损耗。
##
## ## 配置（game_config.json 的 damage 段）
##   enabled / max_health / impact_damage_per_mps / scrape_damage_per_mps / min_speed

signal health_changed(ratio: float)
signal destroyed

var _max_health: float = 100.0
var _health: float = 100.0
var _impact_per_mps: float = 0.5
var _scrape_per_mps: float = 1.2
var _min_speed: float = 2.0
var _dead := false

func setup() -> void:
	_load_config()
	_health = _max_health
	_dead = false
	health_changed.emit(get_ratio())

func _load_config() -> void:
	_max_health = maxf(float(ConfigManager.get_value("damage", "max_health", 100.0)), 1.0)
	_impact_per_mps = maxf(float(ConfigManager.get_value("damage", "impact_damage_per_mps", 0.5)), 0.0)
	_scrape_per_mps = maxf(float(ConfigManager.get_value("damage", "scrape_damage_per_mps", 1.2)), 0.0)
	_min_speed = maxf(float(ConfigManager.get_value("damage", "min_speed", 2.0)), 0.0)

## 刚撞上护栏时调用一次：按撞击瞬间车速扣一次健康度
func on_impact(speed: float) -> void:
	if _dead:
		return
	var speed_abs := absf(speed)
	if speed_abs < _min_speed:
		return
	_apply_damage(_impact_per_mps * speed_abs)

## 每物理帧调用：只有正在刮蹭且车速达到阈值时才持续扣健康度
func update(delta: float, speed: float, scraping: bool) -> void:
	if _dead or not scraping:
		return
	var speed_abs := absf(speed)
	if speed_abs < _min_speed:
		return
	_apply_damage(_scrape_per_mps * speed_abs * delta)

func _apply_damage(amount: float) -> void:
	if _dead or amount <= 0.0:
		return
	_health = maxf(_health - amount, 0.0)
	health_changed.emit(get_ratio())
	if _health <= 0.0:
		_dead = true
		DebugLogger.log_msg("车辆健康度归零，行程结束")
		destroyed.emit()

func get_health() -> float:
	return _health

func get_max_health() -> float:
	return _max_health

func get_ratio() -> float:
	return clampf(_health / _max_health, 0.0, 1.0)

func is_destroyed() -> bool:
	return _dead
