class_name TerrainConstants
extends RefCounted
## 地形模块的固定尺度常量（唯一数据源）。
##
## ## 为什么单独成文件
## 这些数值是算法内部的"几何约定"，不是玩家可调参数：混在逻辑代码里，
## 改的时候容易只改一半（例如动了 BUCKET_SIZE 却忘了哈希查询跨度的计算）。
## 把"约定"与"配置"分开后，一眼能看出哪些数字能动、哪些不能。
##
## ## 注意
## 本文件不含任何"可调参数"。玩家能改的东西一律在 config/game_config.json，
## 由 `TerrainConfig` 读取。

## 地形网格相对路面的下沉量：略低于路面，避免与道路网格 z-fighting
const TERRAIN_Y_OFFSET := -0.06
## 道路 / 河流采样点的空间哈希网格边长（米）
const BUCKET_SIZE := 64.0
## 判定"远离道路 / 远离河流"的哨兵距离（米）
const FAR_DISTANCE := 100000.0
## 每条河流的采样段数：决定河谷精度，也决定空间哈希里的点数
const RIVER_STEPS := 220
