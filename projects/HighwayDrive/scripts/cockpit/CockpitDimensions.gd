class_name CockpitDimensions
extends RefCounted
## 座舱内配件的尺寸唯一数据源（与 `CarDimensions` 平行）。
##
## 之前这些数字散落在 `CockpitCamera.gd` 的各个建函数里：
## 想把表盘改大一点、方向盘改小一点、AR 提示条改窄一点，
## 都得在同一个近千行文件里翻找，还得担心改错缩进让整车消失。
## 现在集中一处，改完即生效，组件内部只读这里。
##
## 全部单位为米 / 度。位置与倾角等"装在哪"的量从
## `config/game_config.json` 读；这里只放"长什么样"的固定几何。

# ---------------------------------------------------------------- 仪表组
const DIAL_START_DEG := -135.0      # 0km/h 刻度起始角（表盘左下方）
const DIAL_SWEEP_DEG := 270.0       # 满量程扫过角度（默认值，可被 config 覆盖）
const DIAL_TICK_COUNT := 18         # 刻度分段数（实际画出 19 根刻度线）
const DIAL_MAJOR_EVERY := 3         # 每隔几根画一根主刻度（主刻度带数字）
const DIAL_R := 0.082               # 主表盘半径 → 直径 164mm，接近真车主表
const DIAL_X := -0.098              # 表盘中心相对面板原点的横向偏移
const DIAL_Y := 0.004               # 表盘中心相对面板原点的纵向偏移
const DIAL_TICK_R := 0.011          # 刻度线与圆心的距离余量
const DIAL_NUMBER_R := 0.026        # 数字与圆心的距离余量

const FACE_SIZE_RATIO := Vector2(0.94, 0.92)  # 底板相对配置面板尺寸的比例
const FACE_DEPTH := 0.010
const FACE_Z := 0.006

const DIAL_DEPTH := 0.004
const DIAL_Z := 0.013
const RIM_INNER_MARGIN := 0.005
const RIM_OUTER_MARGIN := 0.003
const RIM_Z := 0.014

const TICK_WIDTH := 0.0045
const TICK_LEN_MAJOR := 0.017
const TICK_LEN_MINOR := 0.010
const TICK_DEPTH := 0.004
const TICK_Z := 0.016
const TICK_COLOR_MAJOR := Color(0.95, 0.97, 1.0)
const TICK_COLOR_MINOR := Color(0.74, 0.78, 0.85)
const TICK_EMISSION := Color(0.42, 0.46, 0.52)
const TICK_EMISSION_ENERGY := 0.9

const NUMBER_FONT_SIZE := 22
const NUMBER_PIXEL_SIZE := 0.00068
const NUMBER_Z := 0.017
const UNIT_FONT_SIZE := 17
const UNIT_OFFSET_Y := -0.040
const UNIT_COLOR := Color(0.68, 0.74, 0.82)

const NEEDLE_PIVOT_Z := 0.020
const NEEDLE_SIZE := Vector3(0.005, 0.062, 0.003)
const NEEDLE_OFFSET_Y := 0.020
const NEEDLE_COLOR := Color(0.95, 0.33, 0.20)
const NEEDLE_CAP_R := 0.009
const NEEDLE_CAP_H := 0.006
const NEEDLE_CAP_Z := 0.004

const SCREEN_SIZE := Vector3(0.150, 0.128, 0.006)
const SCREEN_POS := Vector3(0.096, 0.006, 0.012)
const SPEED_FONT_SIZE := 34
const SPEED_PIXEL_SIZE := 0.00082
const SPEED_POS := Vector3(0.096, 0.046, 0.017)
const SPEED_COLOR := Color(0.70, 0.98, 1.0)
const INFO_FONT_SIZE := 16
const INFO_PIXEL_SIZE := 0.00070
const INFO_POS := Vector3(0.096, -0.012, 0.017)
const INFO_COLOR := Color(0.85, 0.90, 0.96)

# ---------------------------------------------------------------- 方向盘
const WHEEL_INNER_R := 0.150        # 轮圈内径半径 → 直径 300mm（真车约 360）
const WHEEL_OUTER_R := 0.168
const SPOKE_ANGLES := [0.0, 180.0, 90.0]   # 左右各一根 + 下方一根
const SPOKE_LEN := 0.145
const SPOKE_WIDTH := 0.028
const SPOKE_DEPTH := 0.018
const SPOKE_LOWER_SIZE := Vector3(0.024, 0.030, 0.140)  # 下方轮辐（连转向柱）
const SPOKE_RADIUS := 0.072
const HUB_R := 0.048
const HUB_H := 0.045
const COLUMN_TOP_R := 0.042
const COLUMN_BOTTOM_R := 0.055
const COLUMN_H := 0.26
const COLUMN_TILT_DEG := 208.0
const COLUMN_BACK_OFFSET := 0.13    # 转向柱沿盘面轴线向台面延伸的距离
const WHEEL_TRIM_COLOR := Color(0.42, 0.44, 0.48)
const WHEEL_DARK_COLOR := Color(0.16, 0.17, 0.19)
const COLUMN_COLOR := Color(0.13, 0.14, 0.16)

# ---------------------------------------------------------------- AR 抬头提示
const AR_TEXT_OFFSET_Y := 0.030
const AR_TEXT_OUTLINE := 10
const AR_TEXT_OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 0.30)
const AR_BAR_BASE_PAD := 0.008      # 底槽比填充条每边宽出多少
const AR_BAR_BASE_PAD_H := 0.007
const AR_BAR_FILL_INSET := 0.003    # 填充条比底槽矮多少
const AR_BAR_BASE_Z := -0.004
const AR_BAR_MIN_RATIO := 0.08      # 刚过阈值时至少填这一段，避免"没反应"

# ---------------------------------------------------------------- 后视镜
const MIRROR_ANCHOR_X := 0.94       # 镜壳锚点（X 取左右符号）
const MIRROR_ANCHOR_Y := 0.05
const MIRROR_ANCHOR_Z := -0.86
const MIRROR_SHELL_SIZE := Vector3(0.05, 0.10, 0.20)
const MIRROR_STALK_SIZE := Vector3(0.10, 0.024, 0.028)
const MIRROR_STALK_X := 0.875
const MIRROR_STALK_Y := 0.045
const MIRROR_STALK_Z := -0.855
const MIRROR_STALK_YAW := 6.0
const MIRROR_GLASS_SIZE := Vector2(0.20, 0.085)
const MIRROR_GLASS_Z := 0.027
const MIRROR_GLASS_YAW := 20.0
const MIRROR_SHELL_COLOR := Color(0.16, 0.17, 0.19)

const CENTER_FRAME_SIZE := Vector3(0.22, 0.075, 0.02)
const CENTER_FRAME_POS := Vector3(0.0, 0.352, -0.598)
const CENTER_FRAME_TILT_DEG := -10.0
const CENTER_STEM_SIZE := Vector3(0.016, 0.10, 0.016)
const CENTER_STEM_POS := Vector3(0.0, 0.412, -0.604)
const CENTER_GLASS_SIZE := Vector2(0.20, 0.058)
const CENTER_GLASS_POS := Vector3(0.0, 0.352, -0.586)
const CENTER_MOUNT_COLOR := Color(0.12, 0.13, 0.15)
