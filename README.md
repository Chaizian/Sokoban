# 库洛推箱子 · Demo 0.1.0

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

编辑器：新建→选择种类/体素→拖动绘制→结构校验→保存/试玩→返回继续编辑。“文件/高级”可导出/导入JSON及管理见证。草稿可未完成，可玩关卡必须通过结构校验；求解有预算，未知不代表无解。更多见[编辑器说明](docs/editor.md)。

## 验证与导出

```powershell
./tools/verify_project.ps1 -Godot $Godot -Graphics -TimeoutSeconds 300
./tools/verify_packed_build.ps1 -Godot $Godot -Graphics -Minimum
./tools/verify_windows_build.ps1 -Godot $Godot -ReleaseTemplate 'C:/Tools/Godot/windows_release_x86_64.exe' -Graphics
```

编辑器与导出模板必须同版本。工具在工程外隔离副本运行，不修改原工程或个人存档。安装同版本模板后，也可在Godot原生“项目→导出”选择Windows Desktop。必须一起分发KuroSokoban.exe和KuroSokoban.pck，保留引擎和字体许可；不要分发QA程序或把开发日志当试玩资源。

## 数据与版本

内置关卡位于data/levels；存档/设置/自定义关卡位于user://，Windows通常为%APPDATA%/Godot/app_userdata/库洛推箱子。删除存档会丢失个人进度，正常升级无需手工清理。自动保存后台执行，切关和退出等待最新保存；保存失败有重试提示。

[文档索引](docs/README.md) · [玩家说明](docs/demo-play.md) · [试玩反馈表](docs/demo-playtest.md) · [本轮Demo验证](docs/verification/demo-release.md)。早期README及相互冲突的历史操作仅供开发考证，保存在docs/history/，不代表当前规则。

## 资源和已知限制

场景/箱体/图标为项目原创程序化几何，音效为合成PCM。字体来源和固定摘要见assets/fonts/source.json，完整OFL见assets/fonts/OFL.txt；[资源来源](docs/assets-sources.md)。随发布包保留ENGINE-LICENSES.txt与OFL字体许可。

当前只验证本机Windows/RTX3050Ti；其他Windows设备、真人教学理解、最终音画/难度与10000步压力未完成验证。没有音乐，使用临时美术和基础反馈。原完整产品范围中的未完成扩展保持待实现/待验收，不以Demo代替全部产品验收。源码冻结提交仅本地，不自动推送GitHub。
