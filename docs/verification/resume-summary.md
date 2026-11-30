# 继续信息重复重放优化

状态：已实现，专项及独立静态审查通过，导出全阶段PASS；最终新包见demo-readability-v4.md追加。2026-11-29，基线0.4.2未提交工作树。关联R-011长历史体验及恢复有效性。

主菜单过去为显示继续按钮和关名调用restore_session，重复构造全部历史。新增CampaignStore.resume_summary仅返回ok/error/index副本。首次公共_replay验证，键包含完整_resume JSON摘要、当前目录索引及玩法内容hash；加载清缓存，历史/计数/关卡变化重验。标题/revision等按Codec原契约不改变玩法身份，菜单仍实时读目录关名。后台读取先等待join，获得新_resume后自然失效。

不保存可变Session，不替代实际恢复，不修改保存协议/规则/历史上限。真实restore_session仍从头公共重放创建独立会话。返回字典隔离；错误结果也受内容键约束。

## verified

精确4.7.2.stable.official.ed1daf0bf / Windows Mobile D3D12 / RTX3050Ti Laptop，独立APPDATA。

- resume-summary-fixed：18/0，实际_replay计数证明热查询不重复完整重放；真实恢复仍完整、恢复副本独立、早期同长度命令/计数/玩法体素篡改失效、清槽/重载正确。
- 初版17/1：测试把title当作玩法hash变更，与Codec契约不符。改为改名仍有效及体素改变失效，没有放宽业务验证。
- resume-summary-regression：存档290/0、后台故障206/0、test_save_scaling failures=0、菜单55/0、继续保护10/0，均exit0、无SCRIPT ERROR/ERROR。
- long-soak-summary：一万命令/保存/真实冷恢复/全撤销及摘要只读19/0。首次摘要1902.869ms，热查询17.304/16.257/16.894ms；这是API查询样本，不是完整菜单或实际继续耗时。冷读加完整恢复4186.985ms仍未改善。
- Pasteur对固定源码与0.4.2快照差异只读审查，未发现明确可复现HIGH/MED；未自行运行测试。指出的后台join、目录索引、错误一致性缺口已在最终服务专项中补实测，准确计数另追加。
- windows_be99f4fad83e4319b18ba6a703ac6609全部阶段PASS；导出QA精确计数以日志及最终包记录为准，不将静态审查当实测。

命令：Godot --headless --path <工程> -s res://tests/test_resume_summary.gd；一万步图形专项为tests/long_session_soak.gd。实际启动使用Start-Process -WindowStyle Hidden、独立APPDATA/日志和超时；原始证据在工作区.dev-logs对应目录。注册数现134；131基线和后续增补分批覆盖，不声称134一次连续重跑。

## needs validation

其他机器、真人菜单感受、复杂机制反复长局仍未测；一万步首次恢复仍慢。所有实现Agent/审查Agent已交付关闭，无源码提交推送。0.4.2包不包含这项后续缓存，新版本对应关系以demo-readability-v4.md最终追加为准。

最终服务专项resume-summary-final为24/0，exit0且日志清洁，补齐已有缓存后提交新后台快照→摘要主动等待join→重验1001命令→真实恢复指纹一致；目录索引交换/复位；摘要与真实恢复错误说明一致。静态审查指出的三项缺口均有实测。source-final-043导入PASS，Windows QA685/0，运行资源自导出后无变更。
