# BoxWorld经典模式

日期：2026-11-30。状态：源工程已实现，专项已验证；未打包发布。用户确定：采用已审核的Windows BoxWorld版本全部100关，独立经典模式选关，每页20关。

REQ-CLASSIC-001 / AC-CLASSIC-001：100关保持原编号，传统移动/推动/撤销，共用GamePage、GameSession及公共规则。data/levels/boxworld_catalog.json为独立目录，100关自由选择。

REQ-CLASSIC-002 / AC-CLASSIC-002：主菜单→经典模式→5页目录→游玩→下一关/目录/主菜单；目录显示完成状态和有效最佳成绩，返回保留页码，支持页签和前后翻页，Esc返回菜单。第100关完成进入经典结束页，不访问101关；未完成全部关时不声称全通关。

REQ-CLASSIC-003 / AC-CLASSIC-003：user://classic_boxworld/独立profile/resume；主线原目录不变。复用存档完整重放与原子保存。全局设置由主线Store保存并共享，切换模式先完成保存/后台线程屏障。

## 来源和差异

- 地图来源：[Re-Box作者公开源码](https://www.softinnov.org/rebol/rebox.shtml)，归档地址及SHA256见../boxworld/source.json。只静态解压数据，未执行REBOL代码。
- 前61关及100关与[Sokoban.cn](https://sokoban.cn/utility/boxworld.php)公开地图及解法交叉检查。第48关外侧墙有一格差异，第61关Re-Box数据漏一个箱子；二者采用资料站布局，差异保留在source.json。
- 第62～99关解法来自[Matthias Selle公开复刻](http://www.boxworld.matsel.de/daten/deutsch/1.htm)引用的/daten/N.js。数字1/2/3/4转D/U/R/L，0为空标记；不执行脚本。第71关在胜利后仍有多余移动，见证截到首次胜利539步。每条最终见证都经本项目公共规则验证，最终共23465步。
- docs/boxworld/witnesses.json保留100份完整方向命令见证。不是最优解/难度递增/真人试玩声明。
- 下载公开可查不等于分发许可。Thinking Rabbit关卡权利及复刻者来源记录保留，产品再分发授权尚未确认；本轮未发布或上传。

## 实际验证

引擎Godot4.7.2.stable.official.ed1daf0bf；Windows、RTX3050Ti、Mobile/D3D12。执行者Codex，未提交工作树。

| 命令（实际使用D:/godot/Godot_v4.7.2-stable_win64_console.exe） | 结果 |
| --- | --- |
| --headless --path <工程> --script res://tests/test_boxworld.gd | exit0；303检查0失败；100关公共加载及重放通关，23465步 |
| --path <工程> --script res://tests/boxworld_ui.gd | exit0；502检查0失败，1280×720 |
| 上一命令追加 -- --minimum | exit0；502检查0失败，960×540 |
| --headless --path <工程> --script res://tools/check_scripts_compile.gd | exit0；209脚本0损坏 |
| --headless --path <工程> --script res://tests/run_all.gd | exit0；1058通过0失败 |
| --headless --path <工程> --script res://tests/test_voxel_core.gd | exit0；22检查0失败 |
| --headless --path <工程> --script res://tests/test_campaign_store.gd | exit0；290检查0失败 |
| --path <工程> --script res://tests/demo_menu_ui.gd | exit0；61检查0失败 |

图形测试覆盖真实页面、五页各20个按钮、正确编号、前后翻页、返回保留页码、第1关键盘移动通关/结算/下一关、关闭Store后重读独立成绩与继续槽、恢复经典第2关、100关实际命令完成并保存和结束返回。不是100关逐关人工试玩。截图在工作区.dev-logs/classic-page-N-W.png；审核过1280与最低窗口目录图。

首次受限沙箱执行因user://写入不可用及证书存储访问受限产生失败；使用工程外隔离测试目录或授权测试进程重跑后上述结果通过。首次内容测试发现旧12箱校验限制（经典最多46箱），schema3扩大到64，旧协议不变；发现第71关胜利后额外命令并修剪见证。失败没有标通过。

本轮未重跑全部图形专项、独立干净检出或Windows导出；现有0.6.0固定发布包未改。下一步若用户需要新Demo，先核对关卡分发授权，再执行导出与干净源码复现。无Git提交推送。

最终补验：两档图形均502/0（包含全局设置故障屏障）；209脚本0损坏；资源路径427文件0错误0警告。按game-review检查本轮模式切换/持久化/页码边界，主Agent自审，无独立子Agent；发现全局设置失败未被经典退出屏障覆盖，已修复并用阻断文件夹故障及恢复重试回归验证。
