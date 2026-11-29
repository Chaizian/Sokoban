# 显式操作位验收记录

2026-11-28；状态：开发中，未验收。关联AC-123～126，契约explicit-controls.md。实现Agent Ptolemy，主Agent集成验证；Godot4.7.2/Windows/Mobile。以下是待执行项，不是通过记录。

1. Rules公开operate：站位/目标/资源校验，五类动作，非法与取消零副作用，原动作命令不能绕过站位；完整连锁与计数只一次。
2. Loader/草稿：能力顺序、字段类型、ID/引用/数量、同格站位唯一、相邻同高、静态支撑、目标被破坏后的失效提示，畸形JSON不产生SCRIPT ERROR。
3. 图形编辑：放站位、选动作、点击关联目标、擦除/缩图/撤销重做/保存导入/试玩返回。旧能力不静默升级，旧关成绩身份保持。
4. 实际GPU：无站位E不动、多机关邻近也没有方向选择菜单、E不能确认预览、Enter只执行一次、Esc取消、目标标记及最低窗口可见。
5. 公共求解/见证/磁盘恢复、完整回归、独立PCK与原生EXE打包；普通主入口与独立QA区别记录。

启动基线：工作区.dev-checks/station_baseline_2b165c41e7f042ebae517b0eb4a06901，之前攀登87入口分批覆盖通过见contextual-climbing.md，不能外推新切片通过。

未完成：正式旧关迁移、第五章、真人理解/趣味、最终字体音画性能和完整产品交付；本切片不删除其余正式需求。无Git提交推送、购买或账户重置。

## 实际执行追加

verified：纯专项explicit_pure.log、默认/minimum GPU explicit_gpu_default/minimum.log均failures=0。新增五类非法action输入后station-action-green.log仍0失败、退出0；独立审查确认action类型绕过HIGH已修复关闭，未修改项目文件。解法见证校验整数type引发脚本异常由旧test_solution_witness复现，补字符串短路后station-witness-fix.log为54项0失败。红测station-action-red.log及首轮整体验证失败历史保留，退出0但含SCRIPT ERROR的运行不计通过。

verified：公共演示见证explicit-controls-witness.json为operate detonator→R→R，3动作/2移动/1推动；checkpoint为引爆后完整局面，不是空初态。跨三个独立进程恢复测试tagged_resume_3e94790baa05421093762687d06f66b2，保存5/0、恢复11/0、成绩确认5/0，均退出0；覆盖实际operate命令与破坏状态、恢复历史、撤销再重放完成。

verified：首轮Windows隔离构建windows_52bdd286407b441990e192bffc0d2311，普通EXE与QA构建导出成功，真实GPU最低窗口QA26项0失败，新增操作位纯E/Enter完整交付与撤销、编辑器JSON往返。PCK packed_e28be945e2284e39bc29258d3aa710b3同样26/0；此两构建早于最后类型拒绝修复，不能外推畸形输入已修复，最终重建另记。资源引用检查294文件0错误0警告，station-paths.log。

主Agent查看默认/最低窗口截图中的操作位范围、资源预览、确认按钮和编辑画布；按钮合成信号/键盘事件不等同真人鼠标命中和理解度。编辑器已32工具，先选操作位类型放站位，再点击同高相邻目标；强化位无目标。正式旧关/旧导入保持原交互，新草稿默认新版。完整89入口最终批次与修复后原生构建运行中，不能提前标通过。

## 最终结果（覆盖上方进行中状态）

verified：修复后独立无缓存副本station_verified_bedc27f2bb104d2aad43748d39cd7549，import退出0；`verify_project.ps1 -Graphics`一次连续89入口全部PASS、146脚本0损坏、退出0。summary：工作区`.dev-checks/.dev-logs/verify_2d59a4bcb2a245ff9240e44b58fa0548/summary.json`。当前335个脚本/测试/资源/工具与冻结副本逐文件SHA256零差异，manifest为`.dev-logs/station-final-manifest.json`。

verified：修复后原生构建windows_cd507989b0844929bb116813b1341a9f的所有阶段PASS，QA26项0失败；普通主入口从empty目录GPU启动`--quit-after 90`退出0、无引擎/脚本错误。QA是独立入口，普通主入口仅启动烟测，不标完整人工首次体验通过。PCK26项通过属于上方注明的类型修复前版本；最新原生已覆盖修复后资源和规则。

独立审查HIGH已复核关闭，两个Agent已关闭，全部自有测试进程结束；最后实读5h剩72%、周69%，警戒5%。未提交/推送Git，未购买/重置账户。下一步正式高度关逐关迁移与教学复查，不继续叠加新操作菜单。
