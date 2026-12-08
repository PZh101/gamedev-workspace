# 游戏开发工作区

本目录统一管理多个 Godot 游戏项目、引擎版本和构建脚本。

## 目录结构

```text
.
├── projects/                  # 所有 Godot 项目，一个项目一个目录
│   └── AdventureGame/
├── engine/                    # 引擎按版本隔离，如 godot-4.2.2-stable/
├── downloads/                 # 引擎原始压缩包
├── tools/                     # 通用脚本
│   ├── run_game.ps1
│   └── build_game.ps1
├── build/                     # 导出产物，按项目分目录
├── AGENTS.md                  # AI 协作与工程规范
└── .gitignore
```

## 环境要求

- PowerShell 7 或更高版本
- Godot 引擎放在 `engine/godot-<版本>/` 下，每个版本保留 `Godot_*_win64.exe` 与 `Godot_*_win64_console.exe`

## 常用命令

在根目录执行（默认项目 `AdventureGame`、引擎版本 `4.2.2-stable`）：

```powershell
./tools/run_game.ps1                                      # 启动游戏
./tools/run_game.ps1 -Project OtherGame -EngineVersion 4.3-stable
./tools/build_game.ps1                                    # 导入 + 校验 + 导出
./tools/build_game.ps1 -Project OtherGame
```

`build_game.ps1` 在有 `export_presets.cfg` 时导出到 `build/<项目名>/`，否则只做资源导入与脚本校验。
用 `-Platform Windows|Linux|Android|All` 选择目标平台，用 `-Configuration release|debug` 选择发行/调试模板。
`tools/make_icons.ps1` 可生成项目的桌面图标与 Android 自适应启动图标。

## 新增项目

1. 在 `projects/` 下创建项目目录，并确保其中有 `project.godot`。
2. 如需新引擎版本，解压到 `engine/godot-<版本>/`，压缩包可放 `downloads/`。
3. 在项目内写 `README.md`，说明引擎版本、入口场景和玩法。
4. 用 `./tools/run_game.ps1 -Project <项目名>` 启动验证。

## 约定

- 项目内部统一使用 `res://` 引用资源，移动项目目录不会破坏引用。
- 临时测试文件放项目内 `_temp/`，不要污染 `scenes/`、`scripts/`（`.gitignore` 已忽略）。
- 跨项目共享素材请放在 `shared/` 作为素材源，使用时复制到各项目；Godot 项目不直接引用外部路径。
- 导出产物只放 `build/`，不提交到版本库。
