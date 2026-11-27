# 第四章正式流程与旧档兼容验收

2026-11-27；当前未提交工作树。状态：本切片自动验收verified，真人体验和发行待验。设计与AC-103～106见`../chapter04-campaign.md`。不能将先行灰盒的74入口结论外推到新增正式目录。

## 已观察的检查

实际引擎`4.7.2.stable.official.ed1daf0bf`。正式目录追加前运行独立目录probe，退出1、expected twelve entries got9（`.dev-logs/c04-catalog-red.log`）；追加后同一probe退出0，twelve entries valid（`c04-catalog-green.log`）。三关复制自原先行体验，仅替换稳定ID为c04_01～03，保留revision1、规则、几何、提示和命令语义。

旧九关源文件SHA256前后逐项一致，快照`.dev-logs/c04-old-level-hashes.json`。旧档服务最终1956项0失败（早期1911项为增加见证/cap身份断言前版本），日志`.dev-logs/c04-campaign-regression.log`；既有Store290/0。GPU默认及最低960×540两档各482/0，日志c04-campaign-ui-r2.log与c04-campaign-ui-minimum.log。覆盖第三章章末实际重玩进入第四章、三关逐命令公共全状态对照、第一关融冰落货后保存/销毁重建App/继续/撤销、逐关成绩/选关/章末与12记录重启；这里的重启是同进程重建App，不声称独立进程。按钮采用pressed信号，键盘采用InputEventKey，不证明所有鼠标命中/遮挡。主Agent实际检查第二关初始截图中的标题、目标、低槽、右侧帮助，未代替真人趣味评分。

独立无缓存源码副本首次import退出0，完整`tools/verify_project.ps1 -Godot <4.7.2引擎> -Graphics`全部76入口PASS，125脚本0损坏。证据`.dev-checks/c04campaign_cd32b307f02c4ceb8ec6ae9c9282e02a/.dev-logs/verify_38b986d4339a4e0a9137ac582ea7ec53/summary.json`。该冻结版本不包含随后tagged_goals功能，不能外推它通过。资源路径检查252文件0错误0警告。

独立Goodall只读核对固定目录/数据/Store/AppRoot和新服务/UI测试，未发现可复现HIGH/MED/LOW；没有独立重跑Godot，全量结果由主Agent执行。AC-103～106在上述边界内verified。

## 已知边界

真人无提示理解、三关趣味与难度排序、最终字体/材质/音画、性能测量及独立导出仍待验证。无Git提交推送，不执行账户重置或付费。
