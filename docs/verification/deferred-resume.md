# D2 最小后端：延后恢复见证验证

状态：已实现，后端专项 verified；UI/发布包 needs validation。更新：2026-11-30。
关联：cold-restore-plan.md D2、ADR-0009、R-011。
执行者：Codex；未提交工作树，保留本轮开始前的所有修改。

## 接口与边界

- `load_all(validate_resume: bool = true)`：默认继续执行原有同步摘要验证。显式 false 仅略过末尾 resume_summary 公共命令重放；目录、读取、版本、迁移、结构、备份处理仍执行。
- `resume_presence() -> Dictionary`：先完成既有后台 finish 屏障，返回独立的 exists/bool、index/int、status/String、error/String。无记录或合法 empty marker 为 absent；存在且结构与玩法身份合法但未经完整证明为 unverified；结构/目录/玩法 hash 错误为 invalid。无匹配目录 index=-1。
- 只有完整恢复文档摘要、目录索引、玩法 hash 与已有 summary 缓存身份相符时才复用 valid/invalid 证明；标题不属于玩法 hash。未验证不能解释为无记录。
- 读盘拒绝的槽仍保留内存错误标识以保护 Start 确认，包括仅剩坏备份的情况。无新增持久字段。查询不写盘、不返回 Session、不创建任务、不调用 _replay。
- 点击继续由控制器使用已有 begin_restore/RestoreJob，完整成功后才移交真实游戏；本次不缓存 Job 结果。legacy has_resume/resume_summary/restore_session 同步语义保留。
- clear_resume 沿用原有内存清槽及写盘结果语义，调用者仍必须处理保存失败；本切片没有更改原子写入策略。

## verified：执行记录

实际引擎版本命令：`D:/godot/Godot_v4.7.2-stable_win64_console.exe --version`，exit 0，输出 `4.7.2.stable.official.ed1daf0bf`。

工作目录 `D:/库洛笔试/库洛推箱子`。最终提升重跑的实际 PowerShell 命令如下（每项独立隐藏进程、60秒超时、stdout/stderr 分离）：

```powershell
$env:APPDATA = Join-Path $env:TEMP 'kuro-d2-backend-elevated-20261130'
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
foreach ($test in @('tests/test_deferred_resume.gd','tests/test_resume_summary.gd','tests/test_restore_job.gd','tests/test_campaign_store.gd','tests/test_background_save.gd','tools/check_scripts_compile.gd')) {
    $name = [IO.Path]::GetFileNameWithoutExtension($test)
    $log = Join-Path $env:APPDATA ($name + '.log')
    $errlog = Join-Path $env:APPDATA ($name + '.err.log')
    $proc = Start-Process -FilePath 'D:/godot/Godot_v4.7.2-stable_win64_console.exe' -ArgumentList @('--headless','--path','D:/库洛笔试/库洛推箱子','--script',('res://' + $test)) -WindowStyle Hidden -RedirectStandardOutput $log -RedirectStandardError $errlog -PassThru
    if (-not $proc.WaitForExit(60000)) { $proc.Kill(); Write-Output "$test TIMEOUT" } else { Write-Output "$test exit=$($proc.ExitCode)" }
    Get-Content $log
    Get-Content $errlog
}
```

| 入口 | exit | 实际结果 |
| --- | --- | --- |
| test_deferred_resume | 0 | DEFERRED_RESUME checks=73 failures=0 |
| test_resume_summary | 0 | RESUME_SUMMARY checks=24 failures=0 |
| test_restore_job | 0 | RESTORE_JOB checks=45 failures=0 |
| test_campaign_store | 0 | CampaignStore: 290 checks, 0 failures |
| test_background_save | 0 | BackgroundSave: 234 checks, 0 failures |
| check_scripts_compile | 0 | COMPILE: 204 scripts, 0 broken |

最终 stderr 均为空，无 SCRIPT ERROR / ERROR:。原始日志位于 `C:/Users/14355/AppData/Local/Temp/kuro-d2-backend-elevated-20261130/`，名称对应入口 `.log` / `.err.log`。

初轮使用 APPDATA=`$env:TEMP/kuro-d2-backend-20261130`、同样隐藏进程、45秒期限；专项当时71/0，其他四项分别24/0、45/0、290/0、234/0，各exit0，但均出现 `ERROR: Failed to read the root certificate store.`。不能将该轮称为干净通过；提升重跑后消失。随后新增“缺主文件、坏备份”两项检查，最终专项73/0。

CountingStore 验证显式 false+presence 零 _replay、默认 load 验证、字典隔离、Job 不缓存证明、协议合法但规则拒绝的命令由 unverified 到实际恢复失败、失败摘要身份失效、标题/玩法变化、目录重排/缺失、后台 join、清槽和 empty marker、防备份复活、坏文件回退、双坏文件、未来主文件/备份禁止覆盖、旧规则归档。Job 原回归含10000历史与完整撤销指纹。

## 审查与未测边界

本次仅实现指定三个文件，未分派 Agent，未提交/推送，未重打包或覆盖 D1 0.5.0。静态检查确认查询无公共重放和写盘路径；发现坏备份存在性遗漏后已修复并回归。`git diff --check -- scripts/services/campaign_store.gd` 无空白错误（Git 有 CRLF 规范化提示）。

needs validation：主Agent负责的 app_root/新UI测试、菜单 Start 确认/继续可用性/恢复页错误展示与真实 Game 应用；本切片未执行图形首次体验、导出版本、干净源码复现、性能预算或其他机器验证。全脚本编译针对当时共享工作树，不等于 UI 验收通过。没有新增场景/资源引用，未单跑路径检查器。测试fixture及日志不是交付源码，既有存档测试另写工作区工程外 `.dev-logs/campaign_*`，没有使用真实玩家存档。

收尾额度读取成功：5h剩余55%，周剩余77%，账户共享；初次读取失败，未根据失败推算余额。

## 2026-11-30 D2集成验证追加

App启动按需证明记录；未知记录保护覆盖，继续才运行D1完整恢复，失败可见且不改原记录。恢复移交不立即重复同步保存，新关仍保存初始槽。备份/读取提示改为面向玩家的中文。只读审查无明确HIGH/MED。

最终deferred-final-regression：后端73/0、存档290/0、图形32/0、画布导航17/0，exit0且无脚本错误。后台234/0、摘要24/0、恢复45/0已在后端集成验证。最终Windows windows_9a693a56fcaa4be8b77294db0317e88a全部阶段通过，QA686/0。138注册入口不是本次完整一次性重跑：D1的136全PASS加D2服务/受影响UI/独立Windows覆盖。保留初期坏fixture触发备份、错误提示被空flush清除、恢复重复验证及画布输入模拟失败日志；画布测试用Input.parse_input_event修正真实光标，不改编辑器生产逻辑。

一万历史样本ready同步段500.852ms、继续2557.466ms、恢复阶段最大帧105.032ms，仅本机样本；不是冷启动总耗时或帧率承诺。真实OS关闭竞争、其他机器和真人仍待验证。0.5.1配对源码复现/摘要随后追加；未提交推送。

最终0.5.1配对包已封装：源码687文件/204脚本，独立source_a44cb897007b44e5b1cff51db4a2de3c核对全部摘要、导入、1058规则、290存档和图形主入口全PASS。游戏ZIP SHA256 2898258ee9a80c4901bd218dfb1d91b4139ba250a66f5ece4be6b6cd3bad734e；源码ZIP da453a487b92c8a99cd8290b8cc80feddc3520a99eba446afa0e1c3b988179f0。后续退出失败切片不在此固定包内；包内文档为封装时快照。

