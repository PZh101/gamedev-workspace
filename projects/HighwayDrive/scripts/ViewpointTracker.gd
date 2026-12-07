class_name ViewpointTracker
extends Node
## 观景点收集逻辑（纯状态机，不碰 UI / 网格）。
##
## ## 状态流转（每个观景点）
##   IDLE ──进入半径──▶ NEAR ──车速≤stop_speed_max──▶ STOPPED ──capture()──▶ CAPTURED
##   离开半径回 IDLE；CAPTURED 不可重复收集。同一时刻只有最近的一处处于 NEAR。
##
## ## 边界条件
##   · 行进中按 E 无效（只有 STOPPED 才可拍照）；
##   · 已收集的观景点不再提示；
##   · 暂停/结算由 Main 拦截输入，本类不做暂停判断；
##   · 存档中不存在的观景点 id（换了风景种子）直接忽略，不影响进度。
##
## ## 存档
##   user://scenic_progress.json，按关卡 id 记录已收集的观景点 id 列表；
##   换关卡读取各自列表，自由驾驶存入 "free"。

signal prompt_changed(text: String, visible: bool)
signal captured(zone: Dictionary, count: int, total: int)
signal progress_changed(text: String)

const SAVE_PATH := "user://scenic_progress.json"

var _zones: Array = []
var _captured: Dictionary = {}
var _level_id := ""
var _stop_speed_max := 1.0
var _active: Dictionary = {}
var _stopped := false
var _prompt_text := ""
var _prompt_visible := false

func setup(zones: Array, level_id: String) -> void:
	_zones = zones
	_level_id = level_id
	_stop_speed_max = float(ConfigManager.get_value("viewpoints", "stop_speed_max", 1.0))
	_captured.clear()
	_active.clear()
	_stopped = false
	_load_progress()
	_emit_progress()

## 每物理帧调用：更新“最近未收集观景点”与停车状态
func update(pos: Vector3, speed: float) -> void:
	var nearest: Dictionary = {}
	var best := INF
	for zone in _zones:
		var id := str(zone.get("id", ""))
		if _captured.has(id):
			continue
		var c: Vector3 = zone["center"]
		var d := Vector2(c.x - pos.x, c.z - pos.z).length()
		if d <= float(zone["radius"]) and d < best:
			best = d
			nearest = zone
	var nid := str(nearest.get("id", ""))
	var changed := nid != str(_active.get("id", ""))
	_active = nearest
	var stopped := speed <= _stop_speed_max
	if stopped != _stopped:
		changed = true
		_stopped = stopped
	if changed:
		_refresh_prompt()

## 拍照：仅当“停在观景台里”时生效。返回是否成功收集
func capture() -> bool:
	if _active.is_empty() or not _stopped:
		return false
	var id := str(_active.get("id", ""))
	if id.is_empty() or _captured.has(id):
		return false
	_captured[id] = true
	_save_progress()
	var zone: Dictionary = _active
	_active = {}
	_stopped = false
	_set_prompt("", false)
	var count := _captured_count()
	captured.emit(zone, count, _zones.size())
	_emit_progress()
	return true

## 已收录的观景点 id（供车机屏过滤已打卡点）
func get_captured_ids() -> Array:
	var ids: Array = []
	for id: String in _captured:
		ids.append(id)
	return ids

## 已收集数量（只统计当前关卡里实际存在的观景点）
func _captured_count() -> int:
	var count := 0
	for zone in _zones:
		if _captured.has(str(zone.get("id", ""))):
			count += 1
	return count

func _refresh_prompt() -> void:
	if _active.is_empty():
		_set_prompt("", false)
		return
	var label := str(_active.get("label", ""))
	if _stopped:
		_set_prompt("按 E 拍照 · %s" % label, true)
	else:
		_set_prompt("观景点 · %s（停稳后按 E 拍照）" % label, true)

func _set_prompt(text: String, visible: bool) -> void:
	if text == _prompt_text and visible == _prompt_visible:
		return
	_prompt_text = text
	_prompt_visible = visible
	prompt_changed.emit(text, visible)

func _emit_progress() -> void:
	progress_changed.emit("观景点 %d/%d" % [_captured_count(), _zones.size()])

# ---------------------------------------------------------------- 存档

func _load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return
	var levels: Dictionary = (data as Dictionary).get("levels", {})
	var saved: Array = levels.get(_level_id, [])
	for id in saved:
		_captured[str(id)] = true

func _save_progress() -> void:
	var levels: Dictionary = {}
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			var data: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(data) == TYPE_DICTIONARY:
				levels = (data as Dictionary).get("levels", {})
	var ids: Array = []
	for id: String in _captured:
		ids.append(id)
	levels[_level_id] = ids
	var out := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if out == null:
		return
	out.store_string(JSON.stringify({"levels": levels}, "  "))
	out.close()
