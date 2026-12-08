class_name TouchConstants
extends RefCounted
## 触屏控件的唯一布局 / 视觉数据源。
##
## 布局按「锚点 + 相对偏移」描述：anchor 取屏幕比例（左下=(0,1)、右下=(1,1)），
## offset 是相对锚点的像素偏移，尺寸统一按 button_scale 缩放。
## 组件内部不得再写死按钮坐标；调布局只改这个文件。

const COL_BG := Color(0.05, 0.08, 0.14, 0.90)
const COL_BG_PRESSED := Color(0.96, 0.73, 0.28, 0.92)
const COL_BORDER := Color(1.0, 0.80, 0.30, 0.30)
const COL_BORDER_PRESSED := Color(1.0, 0.86, 0.45, 1.0)
const COL_TEXT := Color(0.92, 0.94, 0.98, 1.0)
const COL_TEXT_PRESSED := Color(0.10, 0.13, 0.20, 1.0)
const CORNER_RATIO := 0.18
const BORDER_WIDTH := 2

const STEER_SIZE := 130.0
const STEER_MARGIN := 36.0
const STEER_GAP := 16.0

const PEDAL_SIZE := 130.0
const PEDAL_MARGIN := 24.0
const PEDAL_GAP := 16.0

const UTILITY_SIZE := 62.0
const UTILITY_RIGHT := 24.0
const UTILITY_TOP := 96.0
const UTILITY_GAP := 14.0

## 所有按键规格。kind 决定强度来源：steer / pedal / utility。
static func build_buttons() -> Array[Dictionary]:
	var list: Array[Dictionary] = []

	# 左下：左转 / 右转
	list.append({
		"id": "steer_left", "action": "steer_left", "label": "←", "hold": true,
		"kind": "steer", "font_size": 52,
		"anchor": Vector2(0.0, 1.0),
		"offset": Vector2(STEER_MARGIN, -STEER_MARGIN - STEER_SIZE),
		"size": Vector2(STEER_SIZE, STEER_SIZE),
	})
	list.append({
		"id": "steer_right", "action": "steer_right", "label": "→", "hold": true,
		"kind": "steer", "font_size": 52,
		"anchor": Vector2(0.0, 1.0),
		"offset": Vector2(STEER_MARGIN + STEER_SIZE + STEER_GAP, -STEER_MARGIN - STEER_SIZE),
		"size": Vector2(STEER_SIZE, STEER_SIZE),
	})

	# 右下：油门 / 刹车，贴屏幕右下角（油量/健康条已移至左上）。
	# 油门放在最下方（最常用、右拇指最省力），刹车在它上方。
	list.append({
		"id": "brake", "action": "brake", "label": "刹车", "hold": true,
		"kind": "pedal", "font_size": 28,
		"anchor": Vector2(1.0, 1.0),
		"offset": Vector2(-PEDAL_MARGIN - PEDAL_SIZE,
			-PEDAL_MARGIN - PEDAL_SIZE * 2.0 - PEDAL_GAP),
		"size": Vector2(PEDAL_SIZE, PEDAL_SIZE),
	})
	list.append({
		"id": "throttle", "action": "throttle", "label": "油门", "hold": true,
		"kind": "pedal", "font_size": 28,
		"anchor": Vector2(1.0, 1.0),
		"offset": Vector2(-PEDAL_MARGIN - PEDAL_SIZE, -PEDAL_MARGIN - PEDAL_SIZE),
		"size": Vector2(PEDAL_SIZE, PEDAL_SIZE),
	})

	# 右侧竖排：暂停 / 视角 / 拍照 / 手刹（点按类）
	var utilities := [
		{"id": "pause_game", "action": "pause_game", "label": "暂停"},
		{"id": "camera_switch", "action": "camera_switch", "label": "视角"},
		{"id": "interact", "action": "interact", "label": "拍照"},
		{"id": "parking_brake", "action": "parking_brake", "label": "手刹"},
	]
	for i in utilities.size():
		var item: Dictionary = utilities[i]
		list.append({
			"id": item["id"], "action": item["action"], "label": item["label"],
			"hold": false, "kind": "utility", "font_size": 22,
			"anchor": Vector2(1.0, 0.0),
			"offset": Vector2(-UTILITY_RIGHT - UTILITY_SIZE,
				UTILITY_TOP + i * (UTILITY_SIZE + UTILITY_GAP)),
			"size": Vector2(UTILITY_SIZE, UTILITY_SIZE),
		})

	return list
