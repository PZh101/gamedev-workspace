extends Node
## 临时验证脚本：测量进入关卡的逐帧耗时 + 截图检查道路标线连贯性
const SHOT_DIR := "res://_shots/"

var _t0 := 0
var _max_delta := 0.0
var _slow_frames := 0
var _long_frames := 0
var _frames_before_ready := 0
var _gen_ms := 0
var _phase := 0
var _elapsed := 0.0
var _shot_idx := 0
var _shot_times := [0.4, 1.2, 2.4, 4.0]
var _max_after_ready := 0.0

func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	# 跳过菜单直接进关卡（自由驾驶），从第一帧开始统计
	await get_tree().process_frame
	LevelManager.start_level({})
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

var _dbg_frames := 0

func _process(delta: float) -> void:
	_dbg_frames += 1
	if _dbg_frames % 60 == 0:
		var s := get_tree().current_scene
		print("[Bench] frame=%d phase=%d scene=%s elapsed=%.2f" % [
			_dbg_frames, _phase, (s.name if s != null else "null"), _elapsed])
	var d := delta * 1000.0
	if d > _max_delta:
		_max_delta = d
	if d > 50.0:
		_slow_frames += 1
	if d > 100.0:
		_long_frames += 1

	var scene := get_tree().current_scene
	if scene == null or scene.name != "Main":
		return

	if _phase == 0:
		_frames_before_ready += 1
		if scene.get_node_or_null("HUD/LoadingLabel") == null:
			_gen_ms = Time.get_ticks_msec() - _t0
			_phase = 1
			_elapsed = 0.0
			Input.action_press("throttle")
		return

	_elapsed += delta
	if d > _max_after_ready:
		_max_after_ready = d
	if _shot_idx < _shot_times.size() and _elapsed >= _shot_times[_shot_idx]:
		_shot_idx += 1
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(SHOT_DIR + "line_%02d.png" % _shot_idx)
	if _elapsed > 4.8:
		_write_report()
		get_tree().quit()

func _write_report() -> void:
	var f := FileAccess.open(SHOT_DIR + "bench.txt", FileAccess.WRITE)
	f.store_string("gen_to_ready_ms=%d\nframes_during_gen=%d\nmax_frame_ms=%.1f\nslow_frames_gt50ms=%d\nlong_frames_gt100ms=%d\nmax_frame_after_ready_ms=%.1f\n" % [
		_gen_ms, _frames_before_ready, _max_delta, _slow_frames, _long_frames, _max_after_ready])
	f.close()
