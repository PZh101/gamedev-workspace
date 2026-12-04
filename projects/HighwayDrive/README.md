# HighwayDrive（公路驾驶）

第一视角驾驶室开车游戏，在弯曲的公路上无尽前行。

## 基本信息

- 引擎版本：Godot 4.2.2-stable
- 入口场景：`res://scenes/Main.tscn`
- 目标平台：Windows 桌面（暂未配置导出）
- 分辨率：1280×720

## 玩法

- 驾驶室固定第一视角，车辆自动向前行驶
- 使用 ← / → 或 A / D 控制左右转向；方向盘转角有上限、松手自动回正，转向速率随车速变化
- 转向时驾驶室内的方向盘随转向力度同步转动，两侧后视镜实时呈现车辆后方与车身侧面
- 公路弯曲且无限循环，路面带车道虚线、两侧边线与行道树，没有障碍物
- 道路有宽度，碰到边界时速度下降且被限制在路面内；离开边界后逐渐恢复基础车速

## 操作

| 按键 | 作用 |
|---|---|
| ← / A | 左转 |
| → / D | 右转 |

## 配置

所有数值集中在 `config/game_config.json`，修改后重启游戏生效。主要参数：

| 分组 | 参数 | 说明 |
|---|---|---|
| vehicle | `base_speed` / `min_speed` | 基础车速 / 越界后的最低车速（单位 m/s） |
| vehicle | `max_steer_angle` | 方向盘最大转角（弧度），决定转向极限 |
| vehicle | `steer_rate` / `steer_return_rate` | 打方向速度 / 松手回正速度 |
| vehicle | `max_yaw_rate` | 满舵时的航向角速率上限（弧度/秒），决定转向极限 |
| vehicle | `recovery_rate` | 离开边界后速度恢复速率 |
| boundary | `slowdown_factor` | 碰边界时的速度折减系数 |
| road | `width` / `curvature_amplitude` | 路宽 / 弯道曲率振幅 |
| road | `marker_spacing` / `tree_spacing` | 车道虚线 / 行道树间距（米） |
| camera | `mirror_viewport_size` | 后视镜副视口分辨率 |
| debug | `enabled` | 是否输出调试日志 |

## 开发状态

当前为占位原型（Greyboxing）：纯色几何体搭建道路、车辆与驾驶室，优先验证转向手感与弯道体验，确认后再替换美术资源。

## 启动验证

在仓库根目录执行：

```powershell
./tools/run_game.ps1 -Project HighwayDrive
```
