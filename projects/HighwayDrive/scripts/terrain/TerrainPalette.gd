class_name TerrainPalette
extends RefCounted
## 顶点色板：草地斑驳 / 沿路风景带 / 陡坡岩石 / 泥土斑块 / 河岸沙土。
##
## ## 为什么色板要独立
## 顶点色回答的是"这片地面看起来像什么"，与"地面有多高"完全正交。
## 调色时不该去翻地形高度代码，改高度也不该顺手动到颜色规则。
##
## ## 混色顺序不能改
## 先按噪声在草地色板里取基色 → 沿路风景带覆盖基色 → 陡坡叠岩石 →
## 泥土斑块 → 最后叠河岸沙土。后两步是"叠加"而非"替换"，
## 所以河岸的沙土带会盖住陡坡的岩石色。调整顺序会明显改变观感。

var cfg: TerrainConfig
var noise: TerrainNoise
var route = null  ## ScenicRoute 实例（可为 null，未启用时回退原色板）

static func create(c: TerrainConfig, n: TerrainNoise) -> TerrainPalette:
	var p := TerrainPalette.new()
	p.cfg = c
	p.noise = n
	return p

## 计算某个地形顶点的颜色
func color_at(pos: Vector2, slope: float, river_dist: float,
		road_dist: float, seg_s: float) -> Color:
	var b := noise.biome.get_noise_2d(pos.x, pos.y)
	var base := palette_color(cfg.grass_colors, (b + 1.0) * 0.5)
	# 沿路风景带：路侧 600m 内按当前里程段的色板着色，行驶时两侧色彩随段变化
	if route != null and route.is_ready() and road_dist < 600.0 and seg_s >= 0.0:
		var info: Dictionary = route.sample(seg_s)
		var pal: Array = info.get("ground", [])
		if not pal.is_empty():
			base = palette_color(pal, (b + 1.0) * 0.5)
	if slope > 0.9:
		# 陡坡（峡谷崖壁/山路）露出岩石色
		base = base.lerp(cfg.rock_color, clampf((slope - 0.9) / 0.6, 0.0, 1.0))
	elif b > 0.45:
		# 高值区夹杂泥土色斑块
		base = base.lerp(cfg.dirt_color, clampf((b - 0.45) / 0.4, 0.0, 0.8))
	if river_dist < cfg.bank_width:
		# 河岸沙土带
		base = base.lerp(cfg.sand_color, clampf((cfg.bank_width - river_dist) / (cfg.bank_width * 0.5), 0.0, 0.85))
	return base

## 在一组 RGB 色板里按 t 取色：多段色之间线性插值
func palette_color(palette: Array, t: float) -> Color:
	if palette.is_empty():
		return Color(0.3, 0.5, 0.24)
	if palette.size() == 1:
		var c: Array = palette[0]
		return Color(c[0], c[1], c[2])
	var k := clampf(t, 0.0, 0.999) * float(palette.size() - 1)
	var i := int(k)
	var c0: Array = palette[i]
	var c1: Array = palette[mini(i + 1, palette.size() - 1)]
	var f := k - float(i)
	return Color(lerpf(c0[0], c1[0], f), lerpf(c0[1], c1[1], f), lerpf(c0[2], c1[2], f))
