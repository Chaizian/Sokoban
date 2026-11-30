# 库洛推箱子

一款面向 Windows 的离线单机解谜游戏。在传统推箱子的基础上，加入体素高度、自动机关与元素反应，并提供可直接使用的图形关卡编辑器。

**GitHub 仓库：[Chaizian/Sokoban](https://github.com/Chaizian/Sokoban)**

## 游戏内容

| 模式 | 内容 |
| --- | --- |
| 主线挑战 | 五章共17关，从传统推箱子逐步引入高度、机关、元素与综合解谜；按进度解锁，支持提示、撤销和重开。 |
| 经典模式 | 收录 BoxWorld 100关，保留原编号；每页20关，可自由选关，查看地图预览、完成状态和最佳成绩。 |
| 关卡编辑器 | 图形化放置地板、墙、目标、角色、箱子和机关，支持拖动绘制、编辑撤销、布局检查、保存、试玩及 JSON 导入导出。 |

主线章节：

1. **仓库作业**：传统推箱子，练习绕位、推动顺序和目标附近的空间安排。
2. **层叠遗迹**：利用箱顶、梯面、高低差、落石与喷流改变路线。
3. **机关工坊**：结合弹簧、冰面、传送、粘合与拆胶运输货箱。
4. **元素回廊**：通过水、火、冰与磁力改变场景和箱子的运输方式。
5. **归途工场**：综合前面学到的规则完成五个解谜关卡。

主线与经典模式分别记录进度和继续局面。游戏自动保存成绩与设置，也可以保存、试玩自己制作的关卡。

## 游玩方式

把货箱推到对应的目标框中。箱子通常只能推动、不能拉动；推错后可随时撤销。

| 操作 | 按键 |
| --- | --- |
| 移动、推动箱子 | 方向键 / WASD |
| 撤销一步 | Z |
| 回退到上一次关键动作 | X |
| 重开本关 | R，随后确认 |
| 查看关卡提示 | H |
| 暂停、返回 | Esc |
| 在标记的爆破点引爆 | E |
| 左右旋转视角 | `[` / `]` |
| 切换俯视 / 复位视角 | V / C |
| 查看物块、机关的说明 | 鼠标指向对应对象 |

高度关中，箱后有固定挡块、无法推动且上方有空间时，可朝箱子的方向登上箱顶；墙体需要梯子面才能攀登。弹簧、粘合、拆胶和磁力按场景条件自动触发，具体规则会在首次出现时说明，也可在游戏内重看。

## 使用关卡编辑器

从主菜单进入 **关卡编辑器**：

1. 新建关卡，设置名称、尺寸和编辑高度。
2. 从工具栏选择地形、物块或机关，点击或拖动进行布置。基础关卡需要地面、角色、箱子和目标点。
3. 使用 **检查布局** 查看结构问题；需要时再检查可解性。
4. 使用 **保存草稿** 保留未完成的设计；布局有效后可 **加入自定义关卡** 并 **试玩**。
5. 退出试玩会返回原草稿，继续编辑。通过 **文件 / 高级** 导入或导出 JSON 关卡文件。

编辑快捷键：`Ctrl+S` 保存草稿，`Ctrl+Z` 撤销，`Ctrl+Y` 或 `Ctrl+Shift+Z` 重做。可解性检查受搜索预算限制，显示“未知”不代表关卡无解。

## 获取与运行源码

### 环境要求

- **Godot 标准版 4.7.2**，本工程使用的精确版本为 `4.7.2.stable.official.ed1daf0bf`。
- 当前目标平台为 **Windows x64**，使用 GDScript、Mobile 渲染器及 Windows Direct3D 12 后端。
- 导出游戏时，需要安装与编辑器版本一致的 **Godot 导出模板**。

从 [Godot 官方网站](https://godotengine.org/download/archive/)获取对应版本。源码运行仅依赖 Godot，字体、关卡和游戏资源均随工程提供。

### 获取工程

```powershell
git clone https://github.com/Chaizian/Sokoban.git
Set-Location ./Sokoban
```

也可以从 GitHub 下载源码 ZIP 后解压。工程根目录应包含 `project.godot`、`scenes/`、`scripts/`、`assets/` 和 `data/`。

### 在 Godot 中运行

1. 打开 Godot 项目管理器，选择 **导入**。
2. 选择仓库根目录的 `project.godot`，等待资源导入完成。
3. 打开项目后按 **F5**，运行主场景 `scenes/main.tscn`。

### 从命令行导入、检查并运行

在工程根目录打开 PowerShell，将下方 `$Godot` 替换为本机实际安装路径：

```powershell
$Godot = 'C:/Tools/Godot/Godot_v4.7.2-stable_win64_console.exe'

# 首次获取源码后，导入字体、材质等资源。
& $Godot --headless --path . --import

# 检查所有 GDScript 文件是否可以解析、加载。
& $Godot --headless --path . --script res://tools/check_scripts_compile.gd

# 启动游戏。
& $Godot --path .
```

本工程为 GDScript 项目，源码构建流程是 **资源导入 → 脚本解析检查 → 运行或导出**。请先完成首次导入，再执行脚本检查。

## 导出 Windows 游戏

### 使用编辑器

1. 在 Godot 中通过 **编辑器 → 管理导出模板** 安装同版本模板。
2. 打开 **项目 → 导出**，选择工程附带的 **Windows Desktop** 预设。
3. 导出到 `build/windows/KuroSokoban.exe`。

### 使用命令行

确认已安装同版本导出模板，在工程根目录执行：

```powershell
New-Item -ItemType Directory -Force ./build/windows | Out-Null
& $Godot --headless --path . --import
& $Godot --headless --path . --export-release 'Windows Desktop' ./build/windows/KuroSokoban.exe
```

导出后，将 `KuroSokoban.exe` 与同目录的 `KuroSokoban.pck` 放在一起运行。分发时同时附带所用引擎、字体及其他第三方内容所需的许可说明。导出文件不需要放入源码仓库。

## 源码验证

基础规则检查：

```powershell
& $Godot --headless --path . --script res://tests/run_all.gd
```

需要完整检查时，项目还提供规则、数据、存档、编辑器与图形交互测试：

```powershell
./tools/verify_project.ps1 -Godot $Godot -Graphics -TimeoutSeconds 300
```

图形检查需要可用的桌面与图形设备，执行过程中会启动测试窗口。部分历史关卡见证检查依赖本地开发文档，不属于精简源码仓库的独立验收入口；源码导入、脚本解析和游戏运行请使用上文命令。

## 工程结构

```text
project.godot          工程配置与启动入口
export_presets.cfg    Windows 导出预设
scenes/               场景文件
scripts/              游戏规则、流程、界面、编辑器与存档代码
assets/               字体、材质等源资源及许可
data/                 内置关卡、章节目录与机制演示数据
tests/                自动化验证脚本
tools/                检查、导出和源码整理工具
```

源码仓库包含可复现工程所需的代码、源资源、关卡数据、配置、必要的 `.uid` / `.import` 文件及说明文档。Godot 缓存、构建目录、日志和本地测试输出由 `.gitignore` 排除。

导出的 `.exe` / `.pck` 属于运行包，保存在 `build/windows/`，不随源码提交。导出模板由使用者通过 Godot 安装；个人进度保存在下述用户数据目录中。

## 存档、资源与兼容性

- 存档、设置、自定义关卡保存在 Godot 的 `user://` 目录。Windows 通常为 `%APPDATA%/Godot/app_userdata/库洛推箱子/`；经典进度保存在其 `classic_boxworld/` 子目录。
- 场景模型、箱顶图标和音效使用项目中的程序化资源；中文字体为 Noto Sans CJK，随资源附带 [OFL 许可](assets/fonts/OFL.txt)。
- BoxWorld 经典关卡来源于 Softinnov 的 Rebox 历史关卡包，并与 Sokoban.cn 的 BoxWorld 关卡交叉核对；第三方关卡的再分发许可尚未确认。
- 当前为可玩演示项目。首次加载3D场景或恢复较长的操作历史时可能短暂等待；其他设备及平台的兼容性尚未完整验证。
