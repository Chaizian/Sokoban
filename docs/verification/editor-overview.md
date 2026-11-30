# DEMO-EDITOR-OVERVIEW

状态：已实现、专项GPU验证通过；更新：2026-11-29。关联：REQ-004、AC-012～017（本记录只覆盖视图导航切片，不表示完整编辑器验收）。基线：d82bab5 + 已有0.3.2-preview工作树，保留原未提交修改。执行者：Codex。

## 行为与边界

- 高度/缩放行增加百分比、总览、100%。总览按当前画布可用宽高向下取整，显示24×24完整边界；100%回到32像素并围绕当前视图中心缩放。
- 缩放范围4～48像素，保留4像素滚轮步长和同帧锚点合并。视图变化只更新BuildCanvas，不调用文档编辑或刷新名称，保留输入中的文本。
- 小于16像素时使用简化轮廓：目标圆环、角色圆点、箱子方块与斜线；同格目标环在箱形外侧保留。其他机制在此缩放下只显示概略方块，细节需100%查看。隐藏小格的重量文字和传送配对文字，避免固定内缩造成负尺寸。
- 无新增热键、规则或文档协议。原中键导航、失焦/试玩取消平移、文本快捷键处理保留。

## 实测记录（verified）

引擎：4.7.2.stable.official.ed1daf0bf；D3D12 / Forward Mobile；NVIDIA RTX 3050 Ti Laptop GPU。APPDATA统一隔离至`D:/库洛笔试/.dev-logs/editor-overview-appdata`。GPU输入为SceneTree.root.push_input，真实渲染，非人工鼠标试玩。

运行形式（PowerShell，各脚本独立进程，55秒超时）：

```powershell
$env:APPDATA='D:/库洛笔试/.dev-logs/editor-overview-appdata'
$p=Start-Process 'D:/godot/Godot_v4.7.2-stable_win64_console.exe' -ArgumentList @('--path','D:/库洛笔试/库洛推箱子','--script','res://tests/editor_overview_ui.gd','--log-file','D:/库洛笔试/.dev-logs/editor-overview-clean.log') -WindowStyle Hidden -PassThru
if(-not $p.WaitForExit(55000)){ $p.Kill(); throw 'timeout' }
$p.ExitCode
```

同样形式替换脚本和日志执行两个既有专项：

| 脚本 | 日志前缀editor-overview- | 退出码与结果 |
| --- | --- | --- |
| tests/editor_overview_ui.gd | clean.log | 0；24 checks / 0 failures |
| tests/editor_canvas_navigation_ui.gd | navigation.log | 0；13 checks / 0 failures |
| tests/editor_shortcuts_ui.gd | shortcuts.log | 0；7 checks / 0 failures |

上述最终三次均提权运行，日志无SCRIPT ERROR/ERROR。新专项覆盖两档窗口总览完整边界、按钮可见、邻近右下边缘落笔坐标、共格箱/目标、撤销完整哈希、100%往返、redo保持、视图不增加undo、缩放保留待输入名称。既有专项覆盖锚点/同帧滚轮、中键混合左键、双轴拖动、画布外释放、失焦、试玩往返和原生文本快捷键。`git diff --check`退出0（已有文件换行提示不属于错误）。

截图调查：`D:/库洛笔试/.dev-logs/editor-overview-before.png`显示默认32像素地图下方不可见。成品：`editor-overview-960.png`和`editor-overview-1280.png`，已检查顶部按钮无超宽、地图四边可见、共格目标环/箱形可辨。

保留失败证据：首次启动未形成可用日志；随后发现测试文件缺失并修复。沙箱GPU运行出现证书ERROR，未算clean；后续提权重跑。首版专项2项失败源于重复点击默认已有目标，未产生编辑事务；改用[21,22,0]空格后通过。最终clean日志24/0，原沙箱失败日志为editor-overview-gpu.log。

## 未测与交接

needs validation：独立导出EXE、完整编辑器导入导出闭环、真人可读性/首次体验、所有机关小缩放辨认、非目标分辨率。未测FPS或性能预算，无性能达标主张。未执行全局导入或全回归。仅本文件与editor_page.gd、build_canvas.gd、editor_overview_ui.gd属于本任务修改；没有提交/推送。主Agent可将本记录的专项证据整合入共享tasks/test-plan/editor设计说明。
