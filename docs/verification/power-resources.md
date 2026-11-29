# 一次强化与资源拾取验收记录

## 2026-11-28补记：此前已完成的实际证据

- verified：冻结源码副本`.dev-checks/power_a0862ab1803541fdbd10325ef39d85d8/game`，84入口全PASS、140脚本0损坏；summary位于该副本上级`.dev-logs/verify_65c788fee8624e7eac4edb502f6c5e34/summary.json`。此结果早于后补危险预览修复与第85入口，不覆盖后补改动。
- verified：强化专项59项0失败；独立进程保存/恢复/成绩确认均PASS，工作区证据`.dev-checks/tagged_resume_057afc450fde480b80cd0e1bd7f710bc/`。save.stdout为7项0失败，保留已拾取集合与激活增益的检查点。
- verified：实际限时胶到期落箱压人场景，危险预览文案缺失先复现为失败，修复后`.dev-logs/power-preview-green.log`为`POWER_PREVIEW: danger_and_cancel=true`、退出0；最低窗口`.dev-logs/power-main-gpu-min.log`为POWER GPU failures=0、退出0。
- verified：普通Windows EXE与独立QA EXE导出成功；`.dev-checks/windows_b8127170f93644809180280ba8844fc5/qa.stdout`实际GPU最低窗口18项0失败。QA使用独立主场景，证明打包后的公共规则、组件与存档编辑流程，不能作为普通主入口真人首次体验通过证据；该构建也早于最后危险预览文字修复。
- verified：Windows release x86_64模板来自官方4.7.2发行包HTTPS范围下载，检查ZIP长度/CRC、PE头和实际引擎版本；提取模板SHA256为d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562。未验证整个1.28GB归档的官方SHA512，不宣称已经验证发行签名。模板保留工程外，不纳入源码交付。

以上均为历史实际证据补记；当前正在实施contextual_climbing，不能外推其通过。本轮起始85入口重验首轮spring editor文件导出/导入/草稿3项失败，定位默认user://目录访问问题；已为runner子进程隔离APPDATA并重跑，结果另记，失败日志保留。

2026-11-28补充verified：攀登修改前冻结副本`climb_baseline_166df5bf7b0e4ea1b4112ace9d108322`，隔离APPDATA后完整85入口全部PASS、退出0，summary为`.dev-checks/.dev-logs/verify_af9d7b79bff64adb975657234dd6da51/summary.json`。本次覆盖最后危险预览修复与新增第85入口；不包含正在开发的contextual_climbing。

needs validation：最终字体/音画/性能、真人理解/趣味、第五章和其余正式机制、普通发行主入口完整人工首次体验。

2026-11-27；状态：实施中，尚未验收。关联EX-004/005、AC-115～118。基线为上一轮82入口/134脚本，不能外推新能力通过。

## 计划检查

- 公共命令：激活/取消/重复/无库存，轻箱及失败保留增益，合法重推消费，不能推箱链或胶组；走路与机关不消耗。
- 拾取：角色进入、箱子覆盖、占用/支撑和数量预算，buff/库存/拾取集合全事务撤销、重开、恢复。
- 创作：许可/库存/两种拾取物、属性独立、历史/JSON/校验/试玩/返回；可玩与草稿严格度分开。
- 真实GPU：正常菜单入口，E预览/取消/确认，不新增组合键，HUD和拾取标记，最低窗口可见。
- 兼容与交付：旧十二关内容/初态hash，全命令见证/求解，独立进程恢复与PCK资源闭环；源码外部Skill不作为运行依赖。

以上为计划，实际命令、失败与修复、退出码和未测项在任务交付后追加。真人理解/趣味、最终音画/字体/性能、完整第五章和独立EXE不属于本记录的默认通过范围。
