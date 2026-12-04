# AdventureGame

横版跳跃闯关小游戏，使用 Godot 4.2.2-stable 开发。

## 运行

在根目录执行：

```powershell
./tools/run_game.ps1 -Project AdventureGame
```

入口场景：`res://scenes/main_menu.tscn`

## 操作

- `←` / `→` 或 `A` / `D`：移动
- `空格`：跳跃
- `R`：重开当前关卡

## 玩法与机制

- 共 5 关，抵达终点旗帜进入下一关，通关后显示胜利结算。
- 角色有 **5 格血量**：侧面碰到怪物掉 1 血，踩头可消灭怪物且不掉血。
- 掉出地图扣 1 血并回到本关出生点；血量归零进入游戏结束画面。
- 金币在关卡内收集，死亡结算时显示本局收集数；重新开始恢复满血。

## 目录说明

- `assets/`：图片素材及 Godot 生成的 `.import` 文件
- `scenes/`：关卡、角色、敌人、UI 场景
- `scripts/`：GDScript 逻辑（`effects.gd` 为全局特效单例）
- `project.godot`：项目配置与自动加载注册
