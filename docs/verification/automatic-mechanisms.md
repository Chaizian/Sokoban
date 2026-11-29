# 自动机关实施与验收

2026-11-28；状态：核心规则、正式2～4章和创作链路已实现并完成下述有限验收，完整体验/产品验收未完成。执行：Codex主Agent集成，James规则/编辑器/界面，Plato第三章与4-2候选，Bacon只读核心审查。未提交工作树；Godot 4.7.2.stable.official.ed1daf0bf，Windows/Mobile D3D12/RTX3050Ti Laptop。

## 当前行为与范围

- 第一章经典不变；第二至四章九关revision3，全部采用automatic_mechanisms，移除explicit_controls，只有2-2保留E直接起爆点。第三章三关重绘，无开场胶消耗；4-2重做为冻路、遮挡、持续吸附与侧取。
- 接触弹簧、双槽一次胶合/拆胶、常开同高金属吸引；磁体range默认3、可配1～12，射线遇普通箱/墙/石块受阻，角色不屏蔽场但占位阻挡货物。不吸胶组；同箱/目的格竞争不以ID抢先决定。
- 初态静稳0计数；胶耗尽、接触周期、全部组合/覆盖进入权威态。循环/256预算及危险后果拒绝整动作，资源、计数、历史不变；E爆破无Enter确认。重箱成功推动自动扣补给，最终静稳位置拾取补给。
- 默认图形草稿自动模式，33个工具定义、自动模式隐藏5个旧工具；旧图保持旧语义并隐藏不适用的新拆胶面。显示双槽/耗尽、磁射程有效与灰色遮挡段、初态静稳说明；JSON/草稿/试玩/解法/恢复共用公共规则。无爆破点不显示E引爆快捷提示。
- 历史revision2数据/见证保存在tests/fixtures/chapter02_revision2、chapter03_revision2、chapter04_revision2；旧兼容测试明确加载旧样本，不把新版玩法回退来迎合断言。

## verified：规则、内容与恢复

实际命令均以本机真实Godot路径执行；下列日志位于工作区根.dev-logs，子Agent日志另注明工程内目录。

| 检查 | 结果与证据 |
| --- | --- |
| 自动机关纯规则 | AUTO65/0，automatic-review-green见auto-review-green.log；覆盖拾取/双磁目标竞争、初始化、危险、循环/预算、整撤销与磁盘见证 |
| 玩家触发完整胶→弹簧→拆胶、离开后再接触 | tests/test_auto_chains.gd，1015/0，含固定种子20261128的1000次有效move/undo；auto-action-chains.log，最终整合也通过 |
| 第二章 | 623/0；新旧内容身份迁移通过；最终整合日志test_chapter02_new_controls.log |
| 第三章 | 合并专项4939/0；每关1000次有效move/undo；图形BoardView3D专项870/0、旧入口skip-fuzz861/0。工程.dev-logs/c03-auto-all.log、c03-auto-graphics.log、c03-auto-old-entry.log；主Agent复核九态contact图 |
| 第四章 | 自动专项1017/0；campaign逐前缀保存/重新加载/全态撤销2532/0；新版4-2共44动作44移动11推，只有move，不使用spring/operate |
| 自动演示独立进程恢复 | tools/verify_tagged_resume.ps1 -Demo automatic_mechanisms_demo，import/save/restore/confirm均exit0；.dev-checks/tagged_resume_213591d4122542a8bdba5dd8cfbd2bc2 |
| 全部脚本/资源引用 | 最终157脚本0损坏（automatic-final-compile.log）；check_godot_project.py为315文件0错误0警告 |

正式见证计数（动作/移动/推动）：2-1为24/24/11、2-2为43/42/14、2-3为27/27/12；3-1为29/29/4、3-2为11/11/4、3-3为32/32/6；4-1为27/27/11、4-2为44/44/11、4-3为18/18/5。均为已找到解，不声明最优或唯一。

## verified：干净副本与整合入口

冻结目录：`D:/库洛笔试/.dev-checks/auto_final_d768c8a7fa094200b6028ae72e24ed75`，首次无.godot执行--headless --import，exit0；原始基线auto_baseline_66f588f3f7144f359129cedaeaa05d3f。测试修正与最后界面微调显式同步进副本，不声称全过程完全不变。

最终99个不同入口分批覆盖全部PASS，并非一次连续全绿。汇总`.dev-logs/automatic-full-suite-summary.json`，对应summary位于`.dev-checks/.dev-logs/`：

1. verify_f4b81d5a80a145dc94ccdeddfb9ee5a4：18通过+旧固定胶页面默认模式断言失败。
2. verify_94adcc47a22b47f9974f2d7942aab996：修正后4通过+旧限回合胶页面沿用了新自动默认值而访问turns失败。
3. verify_78671151d8e3489484b53578d890c81f：修正后21通过+campaign超过120秒预算。
4. verify_244ba91d8f6a4408afff413a6df8c109：保留全部campaign断言，上限300秒；56入口全部通过。

默认单入口预算已改300秒；复现：`tools/verify_project.ps1 -Godot <真实引擎路径> -Graphics -TimeoutSeconds 300`。只检查0退出不充分，runner同时检查SCRIPT ERROR/ERROR与失败日志。最终389个工程/脚本/资源/数据/测试/工具文件与副本逐文件SHA256相同，manifest `.dev-logs/automatic-final-manifest.json`；文档不计入该运行源码比对。

额外界面：自动演示默认与960×540均0失败；最低窗口第三章完整流程91/0（automatic-c03-min.log），第四章469/0（automatic-c04-min.log）。最后缩短标签/按需显示E提示后，整合尾批再走默认UI，最终minimum自动专项0失败。旧编辑固定胶补充129/0（automatic-legacy-editor.log）。截图由真实GPU渲染；合成按键和按钮信号不代表真人理解、鼠标命中或趣味通过。

## verified：导出与独立运行

最终Windows版本：`.dev-checks/windows_77a4fb647ae841ec8f4c05a66b61bf84`，tools/verify_windows_build.ps1使用同版本windows_release_x86_64模板，Graphics；import/configure/export/prepare-qa/export-qa/qa/licenses全部exit0，QA39/0（qa.stdout）。从empty目录运行独立QA EXE，覆盖正式2～4章键盘解法、新自动演示、完整撤销、图形导入导出及既有流程；普通KuroSokoban.exe主入口另启动90帧后exit0，main-smoke日志无脚本错误。输出与日志均在工程外，不纳入Git。

PCK独立测试`.dev-checks/packed_65e68d549cd741e2ae45fb7b6757ac32`：import/export/qa均exit0、39/0；这是最后按需E提示/短标签/旧编辑拆胶工具显隐微调前版本，仅保留为PCK链路证据。最终Windows EXE包含这些调整；不将较早PCK称为最终显示版本。

## 失败、修复与独立审查

- auto-field-red.log为玩家屏蔽射线的初次失败；修正为场穿过玩家、货物不能穿人，green及最终专项通过。
- Bacon只读审查发现两个inferred问题，主Agent用真实反例得到auto-review-red.log 65/2：预检拒绝的磁力意图仍被提交，可能两箱重叠；自动分支漏拾取。增加eligible白名单与最终静稳后Power.collect，auto-review-green.log 65/0，Bacon复审两项关闭，无新HIGH/MED；复审本身未重跑，不伪称另一次测试。
- 旧第三章GPU硬编码胶组仍存在的检查已改为真实一次胶耗尽检查点，恢复后比较完整指纹/耗尽数组/历史；不能要求同轮拆分后仍有胶组。首个失败verify_e4897fa952db4c03af936360585957e4保留。
- 旧磁体GPU要验证排斥，必须先导入旧explicit样本；自动模式只提供吸引。首失败verify_fbd84d55954041d6acd089340faef61f，修正后尾批通过。
- 调用过不存在的chapter04_new_controls_ui.gd，失败不计验收；改用真实chapter04_campaign_ui.gd，最低窗口469/0。
- git diff --check退出0，只有既有CRLF规范化提示；未提交、未推送、未购买/重置额度。所有实现/审查Agent已关闭，自有测试进程正常退出。

## needs validation：剩余范围与恢复入口

AC-127～131在上述有限机制/单图子集中有证据；AC-132的创作/往返/当前正式关/打包部分有证据，不能据此标整项或产品完成。

- 完整动作前落点/沿磁轴外推被吸回的预测路径、等强多磁体冲突双向标记尚未完成；现在有箭头、射程有效/灰段、双槽和耗尽标记，不能冒充完整预测反馈。
- 相邻机关文字已缩短，但第三章局部标签重叠仍需人工读图/调整；九态图是事务后静稳状态，不是飞行中动画验收。
- 第三章和4-2按高度趋势重排并检查；第二章及4-1/4-3主要沿用既有几何，尚未完成所有默认镜头初/中/终态的统一无遮挡审计，不能称所有地图高度设计达标。
- 自动稳定性有实际组合/循环/预算/1000次撤销覆盖，不是全机制组合穷举。4-2禁用磁力的必要性、替代路线、唯一/最优未证明。
- 真人首次理解、教学趣味、所有鼠标命中、正式中文字体/最终美术音频、目标设备性能与完整产品首次使用清单仍待验；第五章暂缓，其余原正式扩展未删减。

下一小切片先补只读预测与磁力竞争可视化，再做标签层级与默认镜头遮挡复核；不先加第五章。读取docs/tasks.md与本报告后重查账户额度。

---

以下为本轮启动时的原验收计划，保留历史，不覆盖上面的实测记录。

# 自动机关实施与验收

2026-11-28；状态：开发中，未验收。新设计automatic-mechanisms-redesign.md由用户授权迭代；旧显式操作位报告不代表本次通过。执行：James公共规则/编辑器/显示，Plato独立4-2候选，主Agent集成与证据。

## 必须证明的行为

1. 接触弹簧不用E，可重复接力但同一接触不反复触发，承载/扫掠/落点按同一规则验证。
2. 两箱双槽胶合及拆分分别一次性，已消耗标识/组合/再武装状态完整撤销与恢复；未满足条件不消耗。
3. 同高最近金属持续吸到贴面，遮挡/侧向取走/重新进入/多磁体竞争稳定，不飞越无支撑路，不推箱链或自动拆胶组。
4. 无Enter游戏行动确认；玩家坑/岩浆/落物致死的整动作拒绝且资源计数历史不变，安全冷却/正常下行保留；E合法爆破直接给结果并整事务撤销。
5. 初始静稳结算0动作，失败或循环初态拒绝；运行时循环/预算保护回滚，求解/见证/保存不依赖帧/显示/虚拟角色。
6. 图形创作/双槽和作用面/默认与最低窗口/JSON往返/试玩返回/独立打包；新正式内容逐关重做，旧样本兼容不能混用报告。

以上为计划，不是测量结果。实际命令/日志/退出码、失败与修复、源码冻结目录和未测项在交付后追加。初始基线为工作区.dev-checks/auto_baseline_66f588f3f7144f359129cedaeaa05d3f。

4-2候选由持续吸附而非瞬时发射组织，需新规则真实重放才可称可解；暂不纳入正式成绩，不以画图代替验证。第五章暂缓，真人理解/趣味及最终资源性能仍需后续验收。无Git提交推送。
