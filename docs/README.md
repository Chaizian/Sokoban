# 推箱子统一产品设计基线 1.0

2026-11-27当前已验：正式四章十二关，静态图形标签配对、重量/力量1/2，图形编辑器24工具；82入口全PASS、134脚本0损坏，PCK16/0。最新来源verification/weighted-boxes.md、tagged-goals.md、packed-build.md，统一继续入口tasks.md；第五章和其余扩展/发行仍未完成。下方较早状态均为历史。

2026-11-27最新已验：正式四章十二关，第四章完整流程与旧档兼容通过，76入口/125脚本，证据verification/chapter04-campaign.md；标签配对切片实施中，不能由此报告通过。下方旧目录数为历史。

2026-11-27当前状态：正式目录三章九关；水/火/冰/主动磁力已实现有限切片，编辑器22笔刷；第四章三关作为先行灰盒独立验收，未整章接入。最新内容入口chapter04-design.md、verification/chapter04-all.md，统一恢复入口tasks.md。下方旧轮次的13笔刷/元素待开发/电路计划为历史，电路已按用户要求撤销。

2026-11-26最新增补：整组冰面/传送、限回合胶、撞击破坏已实现，见[规则与兼容性](materials-integration.md)及[验证](verification/materials-timer-impact.md)。当前仍三章九关；下方各轮次为历史。

2026-11-26本轮：持续粘胶固定/组合、整组弹射与重力、解胶已集成；图形编辑器13笔刷。第三章三关组合灰盒已接入，当前三章九关，详见glue-design.md、chapter03-design.md、verification/glue-chapter03.md。原六关持续回归，第四/五章及剩余正式机制仍未完成。下方为历史记录。

2026-11-26最新实施：图形编辑器新增弹簧、冰面与成对传送，离线解法随关卡保存/导出并可重新验证和回放；基础合成音效及主音量。当前两章六关保持，后三章正式内容尚未完成。见[spring-design](spring-design.md)、[ice-design](ice-design.md)、[portal-design](portal-design.md)及[最新验证](verification/materials-witness.md)。下方逐阶段记录为历史。

2026-11-26最新交付：[第二章组合灰盒与跨章流程](verification/chapter02.md)、[基础体素编辑器](verification/editor-v1.md)。三维与编辑器增补验收见[AC-048～061](acceptance-voxel.md)，已实现/待验证边界见tasks.md。

最新实施：[V2b-3喷流与高度遮挡](verification/v2b-jets.md)。已提供动作后只读预演、触险失败和整事务撤销恢复；不代表岩浆/液体、正式第二章或完整危险系统完成。

2026-11-26实施增量：[V2b-1支撑破坏](verification/v2b-support.md)、[V2b-2落石搭路](verification/v2b-rocks.md)。危险遮挡、正式第二章及编辑器仍待开发；实际状态以tasks.md最新检查点为准。

状态：正式开发需求，待实现与验证；日期：2026-11-25。

依据用户要求，基础与扩展正式合并。设计基线确定不代表功能已经实现、测试通过或授权发布。数值参数需要测量调优，不能以调优为由静默删减功能。

最新交付：[V1.5镜头/UI](verification/v1-5.md)、[V2a高度动作与演示](verification/v2a.md)。完整开发状态与恢复入口见[tasks.md](tasks.md)。第二章正式关卡、坍塌/危险和编辑器仍未完成。

## 文档分工

| 文档 | 唯一职责 |
| --- | --- |
| [product.md](product.md) | 正式范围、需求和开发阶段 |
| [gameplay.md](gameplay.md) | 游戏流程、输入、成绩、进度和恢复 |
| [mechanics-expansion.md](mechanics-expansion.md) | 基础与特殊机制、组合边界和事务顺序 |
| [editor.md](editor.md) | 全对象创作、关联、子地图、试玩和分享 |
| [chapters-and-elements.md](chapters-and-elements.md) | 最新五章主线、体素/粘附组合/元素/条件目标增补设计 |
| [chapter01-design.md](chapter01-design.md) | 已接入演示的第一章3关主题、布局、解法与后续试玩点 |
| [voxel-map-architecture.md](voxel-map-architecture.md) | 体素地图方案，V0/V1已实施；后续高度/材质阶段待开发 |
| [voxel-layout-standard.md](voxel-layout-standard.md) | A镜头基准及“左上高、右下低”的高度构图/遮挡审核标准 |
| [verification/voxel-v1.md](verification/voxel-v1.md) | 3D演示、源码副本复现、GPU/输入/存档与审查证据 |
| [verification/v1-5.md](verification/v1-5.md) | 已应用最终镜头、界面收口、三关与两档GPU窗口验证 |
| [level-design.md](level-design.md) | 既有二维布局素材、验证证据与迁移说明 |
| [spatial-3d-proposal.md](spatial-3d-proposal.md) | 体素高度、箱子垫脚/挡危险、弹簧墙/粘胶墙设计（按用户澄清重写，待审核） |
| [architecture.md](architecture.md) | 模块、状态、接口、协作和生成/求解 |
| [data-schema.md](data-schema.md) | 唯一协议、哈希、见证和存档 |
| [test-plan.md](test-plan.md) | 全量验收矩阵及执行证据 |
| [risks.md](risks.md) | 已定范围的技术风险与验证 |
| [决策记录](decisions/0001-unified-baseline.md) | 范围正式纳入与统一契约依据 |

extension-contract.md保留旧链接导航，其内容已经并入正式文件，不再维护第二份协议。想法火花.md保留原始创意，作为来源资料，不能覆盖正式基线。

关卡主线已按用户要求升级为五章：传统、高度、机关体素、元素、综合；详见 [章节与元素](chapters-and-elements.md)。旧53关粒度作废，后来的12关布局保留作素材，已不约束新的总关数。原机制范围保留，新范围需更新协议与验收后实现。逐关设计、精确布局和验证边界见 [level-design.md](level-design.md)、[布局图册](level-layouts/maps.md)及 [重排决策](decisions/0003-complete-levels.md)。历史验证报告保留当时口径，不代表新关卡已实现。

## 新增范围与当前协议边界

当前V0/V1已交付schema3体素空间与第一章三关3D演示，证据见verification/voxel-v1。高度/坍塌、粘附组合、材质/元素反应与条件目标仍需后续规则与创作验证；不能仅加metadata或另维护一套编辑器规则。原M1/M2日志保留当时协议与原型口径，不代表新能力已实现。

## 原基线合并口径

- 原文档基线1.0保留需求来源；当前关卡schema_version=3、ruleset=sokoban、rules_version=2，旧schema2单向导入。各版本号含义不同。
- 基础与特殊关共用对象模型、命令事务、编辑器、历史和重放，按required_features配置能力。
- 原classic_v1仅作为旧样例导入来源，新内容只输出统一协议，不维护两套产品。
- EX-001～012的有限规格全部纳入开发：颜色、拉动、炸墙、力量、拾取/背包、机关、可变目标、双角色、受限规则切换、单层箱中世界、离线生成与JSON分享。
- 阶段是依赖顺序，不代表后面功能可选。无限递归、任意脚本规则和在线服务不属于此次范围。
- 当前项目只做离线单机、单用户；多角色表示同一玩家依次切换，不是多人/多用户。广告、登录/注册、社区、排行榜、云服务、本地多人和联机均不开发，也不列为默认后续工作。文中的分享/发布仅指本地文件导出与校验，不指上线服务。
- 原始想法火花中的广告/社区案例只作为历史资料，不构成需求；本边界优先。详见 [单机边界决策](decisions/0002-offline-single-user.md)。

## 需求地图

| 需求 | 内容 | 验收 |
| --- | --- | --- |
| REQ-001 | 基础规则和撤销 | AC-001～004 |
| REQ-002 | 完整游戏流程 | AC-005～008 |
| REQ-003 | 进度、设置、恢复 | AC-009～011 |
| REQ-004 | 编辑器文件闭环 | AC-012～017 |
| REQ-005 | 教学与验证 | AC-018～020 |
| REQ-006 | 体验与适配 | AC-021～023 |
| REQ-007 | 工程交付 | AC-024～026 |
| REQ-008 | 标签配对和拉动 | AC-027～028 |
| REQ-009 | 道具、强化、拾取 | AC-029～031 |
| REQ-010 | 动态地图、门和目标 | AC-032～034 |
| REQ-011 | 统一创作、协议与见证 | AC-035～037 |
| REQ-012 | 机制教学和组合兼容 | AC-038～040 |
| REQ-013 | 双角色协作 | AC-041 |
| REQ-014 | 受限规则切换 | AC-042 |
| REQ-015 | 单层箱中世界 | AC-043～044 |
| REQ-016 | 离线生成和文件分享 | AC-045～047 |

当前最新交付V0/V1：体素运行模型、3D地图与第一章三关，以及菜单/章节结算、本地进度/成绩/恢复和基础设置，见 [体素验证](verification/voxel-v1.md)。M1/M2记录保留历史。高度/材质/元素、输入设置细项、编辑器及其余正式范围仍待开发，不外推为全产品完成。
