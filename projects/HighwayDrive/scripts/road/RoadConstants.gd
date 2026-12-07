class_name RoadConstants
extends RefCounted
## 道路沿线植被的外观规格（唯一数据源）。
##
## ## 为什么单独成文件
## 树干尺寸、树冠形状与色板是"美术约定"而不是玩家可调参数。
## 混在生成逻辑里，改的时候很容易只改一半（改了树干忘了树冠），
## 而且想换一棵树型就得在几百行生成代码里翻找。
## 集中到常量表后，生成代码只负责"往哪放、放多大"，外观只由这张表决定。
##
## 注意：本文件不含任何"可调参数"。玩家能改的一律在 config/game_config.json。

## 树木/灌木/岩石的外观规格（占位几何体拼装，形状与色板集中在配置外的常量表）
## trunk: [顶半径, 底半径, 高]；crown.shape: cone/sphere/column
const TREE_SPECS := {
	"pine": {
		"trunk": [0.12, 0.20, 1.5],
		"crown": {"shape": "cone", "bottom_radius": 1.2, "height": 3.6, "y": 2.6,
			"colors": [[0.12, 0.34, 0.17], [0.09, 0.30, 0.15], [0.19, 0.42, 0.19]]},
	},
	"broadleaf": {
		"trunk": [0.15, 0.24, 1.7],
		"crown": {"shape": "sphere", "radius": 1.5, "height": 2.6, "y": 2.9,
			"colors": [[0.24, 0.48, 0.20], [0.35, 0.55, 0.22], [0.16, 0.42, 0.24]]},
	},
	"poplar": {
		"trunk": [0.10, 0.16, 1.2],
		"crown": {"shape": "column", "top_radius": 0.30, "bottom_radius": 0.55, "height": 4.6, "y": 3.3,
			"colors": [[0.16, 0.38, 0.18], [0.22, 0.45, 0.21]]},
	},
	"bush": {
		"trunk": null,
		"crown": {"shape": "sphere", "radius": 0.9, "height": 1.3, "y": 0.55,
			"colors": [[0.30, 0.52, 0.24], [0.26, 0.46, 0.20], [0.38, 0.55, 0.25]]},
	},
	"rock": {
		"trunk": null,
		"crown": {"shape": "sphere", "radius": 1.0, "height": 0.8, "y": 0.3,
			"colors": [[0.44, 0.43, 0.41], [0.38, 0.37, 0.36]]},
	},
}

## 树干色（所有树型共用一根木头色，树冠换色时树干不变）
const TRUNK_COLOR := Color(0.36, 0.26, 0.18)

## 草丛的三档绿色（按段着色用）
const TUFT_COLORS := [[0.28, 0.50, 0.22], [0.38, 0.55, 0.20], [0.22, 0.44, 0.26]]

## 野花的四种花色
const FLOWER_COLORS := [
	[0.95, 0.95, 0.92], [0.92, 0.82, 0.20], [0.85, 0.30, 0.25], [0.60, 0.40, 0.75]
]

## 沥青路面色（公路与设施引道共用，保证"路—停车区"是同一种颜色）
const ROAD_ASPHALT := Color(0.40, 0.41, 0.43)

## 车道方向箭头的占位尺寸（米）：箭杆半宽 / 箭杆长 / 箭头半宽 / 箭头长 / 抬升
const ARROW_SPEC := {
	"shaft_half_width": 0.45,
	"shaft_length": 3.0,
	"head_half_width": 1.05,
	"head_length": 1.6,
	"lift": 0.055,
}

## 观景台的占位几何规格（尺寸唯一数据源；选址与判定阈值在 config 的 viewpoints 段）
## platform: [半径, 高, 径向分段]；bench / pole / sign 为世界尺寸；
## *_offset 为相对观景台中心的局部偏移（沿切线方向摆放）。
const VIEWPOINT_SPEC := {
	"platform": [4.6, 0.24, 12],
	"platform_y": 0.12,
	"bench": [1.8, 0.35, 0.55],
	"bench_offset": [2.4, 0.55, 0.0],
	"pole": [0.14, 3.2, 0.14],
	"pole_offset": [-2.0, 2.0, 0.0],
	"sign": [2.0, 0.9, 0.12],
	"sign_offset": [-2.0, 3.5, 0.0],
	"beacon": 0.28,
	"beacon_offset": [-2.0, 4.05, 0.0],
	# 停车引道：从路缘铺到观景台中心的沥青面（宽 / 厚 / 顶面高于路面）
	# 顶面高于 0.05 的路缘线抬升量，把入口处的白色边线压进沥青下面
	"driveway_width": 7.0,
	"driveway_thickness": 0.16,
	"driveway_top": 0.07,
}

## 服务区的占位几何规格（尺寸唯一数据源；取点比例与判定阈值在 config 的 fuel 段）
const SERVICE_SPEC := {
	"pad": [8.0, 0.16, 16],
	"pad_y": 0.08,
	"roof": [11.0, 0.35, 7.0],
	"roof_y": 5.0,
	"pillar": [0.22, 5.0, 0.22],
	"pillar_xs": [-4.6, 4.6],
	"pillar_zs": [-2.6, 2.6],
	"pillar_y": 2.5,
	"pump": [1.1, 1.9, 0.8],
	"pump_offset": [0.0, 0.95, 2.4],
	"sign_pole": [0.16, 3.4, 0.16],
	"sign_offset": [6.2, 1.7, 0.0],
	"sign_board": [2.2, 1.0, 0.12],
	"board_offset": [6.2, 3.4, 0.0],
	# 停车引道：从路缘铺到服务区中心的沥青面（宽 / 厚 / 顶面高于路面）
	"driveway_width": 10.0,
	"driveway_thickness": 0.16,
	"driveway_top": 0.07,
}
