class_name RoadRandom
extends RefCounted
## 道路生成用的确定性随机流。
##
## ## 为什么要集中管理随机流
## 树木 / 草丛野花 / 地标 / 路牌文案四类生成物各自用一条独立的随机流，
## 流号经 7919 派生后互相错开。这样"新增一类生成物"不会挪动其它类别的
## 随机序列——否则改一处就会让整条公路的植被布局集体漂移。
##
## 每条流的**调用顺序**同样敏感：顺序一变，落点就变。
## 因此各组件必须在自己的 build() 里按固定次序取随机数，不要把 rng 传来传去。

## 确定性随机流：seed >= 0 时结果可复现，< 0 时每次运行随机
static func make_rng(stream: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var seed_val := int(ConfigManager.get_value("scenery", "seed", -1))
	if seed_val < 0:
		rng.randomize()
	else:
		rng.seed = seed_val + stream * 7919
	return rng

## 用指定随机流做 Fisher-Yates 洗牌。
## Godot 4 的 Array.shuffle() 不接受参数（且走全局 RNG），
## 想在 scenery.seed 固定时仍可复现，就必须自己用本地 rng 驱动交换。
static func shuffle_with_rng(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
