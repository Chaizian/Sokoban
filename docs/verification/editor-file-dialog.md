# EDITOR-FILE-DIALOG GUI 验收

状态：专项已验证；更新：2026-11-29；执行：Codex；关联 AC-014～017、AC-035～047 的文件交互子集。未提交工作树，不代表完整编辑器或0.4.1发布包验收。

仅新增 tests/editor_file_dialog_ui.gd 与本文。不修改 runtime、RuntimeState、现有 editor_page、注册表或现有测试/文档。注册由主 Agent 接入。使用 game-skills/workflow/game-test 和 gamedev/godot-ui-control；按用户限定将执行记录置于本文，不改 test-plan。

## verified

Godot 4.7.2.stable.official.ed1daf0bf，Windows，Mobile D3D12，NVIDIA RTX3050Ti Laptop。实际非 headless GUI 的 Input.parse_input_event 合成键盘/鼠标输入；并非真人手工操作，也不是 Windows 原生 shell 文件选择器。断言 use_native_dialog=false 且根窗口 gui_embed_subwindows=true。

- 960×540：31 checks，0 failures，Godot退出码0，stderr为空。
- 1280×720：31 checks，0 failures，Godot退出码0，stderr为空。
- 鼠标点击真实“文件 / 高级”及导出JSON/导入JSON按钮。为确保高级按钮进入可见区域，测试直接调用 ScrollContainer.ensure_control_visible；没有验证真人滚轮找入口。两轮都没有进入 popup fallback；若入口失败，fallback仅继续诊断弹窗本身，保留失败并以1退出。
- 导出文件名 LineEdit获得焦点，直接准备名称，实际Enter确认保存，公共Loader验证合法JSON。
- 导入同文件，通过文件名框选择该文件、实际Enter确认；导入清空编辑历史，canonical定义与导出前语义相同。不模拟列表选中行，不发射file_selected信号。
- 导入/导出各自打开时，准备非空undo/redo和脏文档，CtrlZ/Y/S逐项比较完整导出定义、两栈、saved基线、dirty、draft.json与备份内容，不变。文件名文本本身可以响应CtrlZ，因此确认前恢复待选名称。
- 导入/导出各自Esc关闭，不改变相同快照。
- 使用已有 automatic_mechanisms_demo.json，经现有导入函数准备fixture；只改EditorDocument标题制造历史，未改RuntimeState。目录在独立APPDATA下的user://file_dialog_<PID>，所有文件对话框输出均在该隔离临时目录；Harness.isolate_window。

## 实际命令与历史失败

引擎版本命令：

```powershell
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --version
```

返回4.7.2.stable.official.ed1daf0bf，退出0。

首次sandbox执行：脚本早期版本29项/0失败，Godot退出0，但stderr出现：

```
ERROR: Failed to read the root certificate store.
   at: get_system_ca_certificates (platform/windows/os_windows.cpp:2582)
```

该轮不是clean。日志保留：
C:/Users/14355/AppData/Local/Temp/editor-file-dialog-qa/out.log 和 err.log。
随后强化两栈非空与真实导入历史重置断言，以最终31项版本提升权限复跑。未修改产品来消除错误。

最终实际PowerShell命令（通过require_escalated执行，shell退出0；每个子进程分别取真实ExitCode）：

```powershell
$runDir = Join-Path $env:TEMP 'editor-file-dialog-qa-elevated'
New-Item -ItemType Directory -Force $runDir | Out-Null
$env:APPDATA = Join-Path $runDir 'appdata'
New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
foreach ($mode in @('minimum','wide')) {
    $extra = if ($mode -eq 'wide') { ' -- --wide' } else { '' }
    $proc = Start-Process D:/godot/Godot_v4.7.2-stable_win64_console.exe -ArgumentList ('--path D:/库洛笔试/库洛推箱子 --script res://tests/editor_file_dialog_ui.gd' + $extra) -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runDir/$mode.out.log" -RedirectStandardError "$runDir/$mode.err.log"
    if (-not $proc.WaitForExit(85000)) {
        $proc.Kill()
        'TIMEOUT'
    } else {
        "$mode EXIT=$($proc.ExitCode)"
    }
    Get-Content "$runDir/$mode.out.log"
    Get-Content "$runDir/$mode.err.log"
}
```

脚本另有75秒超时退出2；外部每进程85秒。日志在上述临时目录的minimum.out.log/minimum.err.log与wide.out.log/wide.err.log。最终两轮均无SCRIPT ERROR、ERROR:、BOUNDARY或TIMEOUT；日志结尾分别为：

```
FILE_DIALOG checks=31 failures=0 size=(960, 540)
FILE_DIALOG checks=31 failures=0 size=(1280, 720)
```

结尾实际还带独立user路径。没有发现本范围产品缺陷，无需修改editor_page。

## needs validation / 交接

未测0.4.1独立运行包、Windows原生文件对话框、真人键盘/鼠标体验、文件列表方向键导航、覆盖已有文件确认、非法/高版本JSON、文件权限失败。未做全套回归、干净检出或发布验收。现有大量其他Agent工作树改动保持原状，不能归属本切片。主Agent需将新入口注册到统一runner；本次只有该专项通过，不宣称产品完成。

额度读取5小时剩余37%，周剩余90%；仅调度参考，无分派、提交、推送或付费操作。

2026-11-29主Agent增补：file-dialog-negative最低/宽窗口各38/0、exit0、日志清洁。在真实文件名框Enter选择完整但schema_version=999的文件，Loader拒绝后显示实际版本错误，原定义/undo/redo/saved/草稿和备份字节均不变；不通过发射file_selected冒充确认。旧31计数作为历史保留，当前测试注册已集成。Windows原生shell/覆盖确认/文件列表方向键仍未验。
