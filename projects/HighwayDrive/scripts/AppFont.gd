extends Node
## 全局字体统一入口：Label3D 不继承 project.godot 的 Control 主题字体，
## 需显式指定。集中在此缓存一份，避免各脚本硬编码字体路径。

const FONT_PATH := "res://fonts/SarasaMonoSC/SarasaMonoSC-Regular.ttf"

static var _cached_font: Font = null

## 返回全局字体；加载失败时返回 null，调用方保持引擎默认字体即可。
static func get_font() -> Font:
	if _cached_font == null:
		if ResourceLoader.exists(FONT_PATH):
			_cached_font = load(FONT_PATH) as Font
	return _cached_font
