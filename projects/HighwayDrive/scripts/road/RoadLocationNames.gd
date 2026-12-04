class_name RoadLocationNames
extends RefCounted
## 地名数据源：从 CSV 读取地名，供路牌生成使用。
##
## ## 为什么单独成文件
## 地名是"内容"而不是"几何"：改一份 CSV 就能换掉整条路的路牌文字，
## 不该为此去翻路牌的生成代码。把它做成纯数据模块后，
## 路牌组件只管"把文字立到路肩上"。
##
## ## CSV 格式
## 第一列是地名，可选表头 `name` 会被跳过；重名与空名自动丢弃。

## 地名表路径
const CSV_PATH := "res://config/location_names.csv"

## 读取地名列表（去重、去空、跳过表头）
static func load_names() -> Array[String]:
	var names: Array[String] = []
	if not FileAccess.file_exists(CSV_PATH):
		push_warning("RoadSystem: 找不到地名文件 %s" % CSV_PATH)
		return names

	var file := FileAccess.open(CSV_PATH, FileAccess.READ)
	if file == null:
		return names

	var is_first := true
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		var value := row[0].strip_edges()
		if is_first:
			is_first = false
			if value.to_lower() == "name":
				continue
		if value.is_empty() or names.has(value):
			continue
		names.append(value)
	file.close()
	return names
