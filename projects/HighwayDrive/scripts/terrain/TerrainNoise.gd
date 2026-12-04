class_name TerrainNoise
extends RefCounted
## 三层噪声的唯一持有者（基础丘陵 / 山脉遮罩 / 草地斑驳）。
##
## ## 为什么必须放在一起
## 三层噪声共用同一个种子基准：丘陵用 seed、山脉用 seed+202、
## 草地斑驳用 seed+101。拆到不同文件后，很容易只改其中一处的偏移量，
## 把整片山形带偏，而且这种错误在截图上很难一眼看出来。
##
## ## 顺序不能改
## `FastNoiseLite` 的属性赋值顺序（seed → frequency → octaves → gain）
## 与三层之间的创建顺序都保持原样：任何一处调换都可能改变引擎内部
## 噪声表的状态，进而让山形整体偏移。

## 草地色彩斑驳的频率：始终硬编码，没有对应的 config 项
const BIOME_FREQUENCY := 0.0025

var hills: FastNoiseLite       ## 基础丘陵
var mountains: FastNoiseLite  ## 山脉遮罩
var biome: FastNoiseLite      ## 草地色彩斑驳

## 按配置造出三层噪声
static func create(cfg: TerrainConfig) -> TerrainNoise:
	var t := TerrainNoise.new()
	t.hills = _make(cfg.noise_seed, cfg.noise_frequency, 4)
	t.mountains = _make(cfg.noise_seed + 202, cfg.mountain_frequency, 3)
	t.biome = _make(cfg.noise_seed + 101, BIOME_FREQUENCY, 2)
	return t

## 造一层噪声。属性赋值顺序与早期实现保持一致，避免引擎内部状态差异
static func _make(seed_val: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_gain = 0.5
	return n
