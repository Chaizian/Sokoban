# 库洛推箱子 · Demo 0.6.0 体验预览

本版整理游玩HUD与菜单插画，增强体素顶面/侧面的高差、禁行区域和目标点明暗对比。短规则卡更紧凑，教程显隐和首步不改变棋盘尺寸。设计与实际验证见[画面优化](docs/visual-polish-plan.md)及[HUD验证](docs/verification/hud-visual-polish.md)。

继续游戏显示恢复进度并可取消；保存失败退出提供明确选择。既有存档与规则兼容，未新增交互键。发布包VERSION.json和SOURCE-SNAPSHOT.json记录实际版本及运行源摘要；当前为未提交工作树预览，不代表新的Git冻结。

Windows x64、离线单机、单用户的3D体素解谜游戏。主线5章17关，包含传统推箱、高度、自动机关、水火冰反应和综合运输；内置图形关卡编辑器。本版本为可玩Demo，真人首次体验与其他电脑验证由项目所有者安排，不标记正式产品完成。

## 运行源码

精确版本：Godot **4.7.2.stable.official.ed1daf0bf**，GDScript，Mobile渲染器/Windows D3D12。安装同版本编辑器，导入本目录的project.godot，等待资源导入完成后按F5。游戏不需要Python、Skill或本机绝对路径。中文Noto字体及许可随源码提供。

首次或干净检出可用PowerShell执行（把引擎路径替换为实际安装位置）：

```powershell
$Godot = 'C:/Tools/Godot/Godot_v4.7.2-stable_win64_console.exe'
& $Godot --headless --path . --import
& $Godot --path .
```

## 操作与试玩

方向键/WASD移动、推单箱及条件攀登；箱后被固定墙体挡住时可朝箱方向爬上箱顶，墙只允许梯子面攀登。弹簧、双槽一次胶合/拆胶及磁力自动结算。E仅用于标记爆破点，直接触发，无Enter行动确认。

Z撤销，X回退关键动作，R请求重开，H逐级提示，Esc暂停/返回；[和]转镜头，V俯视，C复位。危险动作整步拒绝。详细规则随关卡出现，可在“操作与图例”重看。

主菜单含继续、开始、选关、编辑器、设置与退出。正常按章节解锁；展示者可在设置开启自由选关。开发预览/机制实验默认不出现在玩家菜单中，仅源码测试显式设置developer_tools=true后可进入。

编辑器：新建→选择种类/体素→拖动绘制→检查布局→保存/试玩→返回继续编辑。“文件/高级”可导出/导入JSON及管理附带解法。草稿可未完成，可玩关卡必须通过布局检查；求解有预算，未知不代表无解。更多见[编辑器说明](docs/editor.md)。

## 验证与导出

```powershell
./tools/verify_project.ps1 -Godot $Godot -Graphics -TimeoutSeconds 300
./tools/verify_packed_build.ps1 -Godot $Godot -Graphics -Minimum
./tools/verify_windows_build.ps1 -Godot $Godot -ReleaseTemplate 'C:/Tools/Godot/windows_release_x86_64.exe' -Graphics
```

编辑器与导出模板必须同版本。工具在工程外隔离副本运行，不修改原工程或个人存档。安装同版本模板后，也可在Godot原生“项目→导出”选择Windows Desktop。必须一起分发KuroSokoban.exe和KuroSokoban.pck，保留引擎和字体许可；不要分发QA程序或把开发日志当试玩资源。

工作树预览可用`tools/package_demo.ps1 -BuildDirectory <验证输出目录> -Destination <发布目录> -Version <版本-preview> -Preview`封装。随后运行`tools/package_source.ps1 -RuntimeDirectory <对应Demo文件夹> -Destination <发布目录>`生成匹配源码ZIP；它核对完整运行摘要，发现源码已变化会拒绝。源码包包含必要UID、测试和文档，排除缓存/二进制/存档，仍须独立解压验证；打包不提交或推送Git。

## 数据与版本

内置关卡位于data/levels；存档/设置/自定义关卡位于user://，Windows通常为%APPDATA%/Godot/app_userdata/库洛推箱子。删除存档会丢失个人进度，正常升级无需手工清理。自动保存后台执行，切关和退出等待最新保存；保存失败有重试提示。

[文档索引](docs/README.md) · [玩家说明](docs/demo-play.md) · [试玩反馈表](docs/demo-playtest.md) · [本轮Demo验证](docs/verification/demo-readability-v4.md)。早期README及相互冲突的历史操作仅供开发考证，保存在docs/history/，不代表当前规则。

## 资源和已知限制

场景/箱体/图标为项目原创程序化几何，音效为合成PCM。字体来源和固定摘要见assets/fonts/source.json，完整OFL见assets/fonts/OFL.txt；[资源来源](docs/assets-sources.md)。随发布包保留ENGINE-LICENSES.txt与OFL字体许可。

当前只验证本机Windows/RTX3050Ti；其他Windows设备、真人教学理解、最终音画/难度与多关长期压力仍待验证。没有音乐，使用临时美术和基础反馈。原完整产品范围中的未完成扩展保持待实现/待验收，不以Demo代替全部产品验收。当前工作树尚未冻结提交，不自动推送GitHub。

源码ZIP复现检查：`./tools/verify_source_archive.ps1 -Archive <源码ZIP绝对路径> -Godot $Godot -Graphics`。结果保留在工程外.dev-checks/source_*；该检查核对源文件摘要和无缓存导入，不替代完整GPU流程、换机及真人试玩。

可选长局压力：使用独立APPDATA运行`& $Godot --path . -s res://tests/long_session_soak.gd`，内部180秒超时。验证一万动作保存、历史上限及全撤销；不属于普通回归，也不代表一万次真实按键或所有关卡性能。[实际样本与边界](docs/verification/long-session-soak.md)。

主菜单只读取继续记录状态；选择继续后分帧完整验证恢复，成功前不创建棋盘。后台保存与同步入口独占移交已验证历史缓存，仍检查命令、状态与计数。[验证与边界](docs/verification/resume-summary.md)。
# 经典模式（2026-11-30源工程增补）

主菜单进入“经典模式”，可按原编号选择BoxWorld的100关；每页20关，共5页。页签可直接跳页，返回选关保留页码；显示通关状态与最佳步数/推动数。经典继续记录与五章主线独立，所有经典关均可直接选择。当前固定0.6.0预览包尚不包含该增补，请运行本源工程。

验证命令：Godot --headless --path . --script res://tests/test_boxworld.gd；图形验证：Godot --path . --script res://tests/boxworld_ui.gd（追加 -- --minimum 验证960×540）。Godot须使用下文固定精确版本及实际可执行路径。来源、差异、分发许可待核对项与实际记录见[经典模式验证](docs/verification/boxworld.md)。
