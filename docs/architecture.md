# 统一技术架构

2026-11-30当前恢复流程：App显式load_all(false)只读结构/版本/备份，resume_presence区分存在与证明；点击继续才由RestoreJob分帧完整重放，成功前不建立GamePage。默认Store.load_all()仍同步完整验证。已恢复会话移交不立即重复保存/重放；错误页返回不执行无会话空flush。0.5.1源码687文件/204脚本独立复现通过，见ADR-0010及verification/deferred-resume.md。下方旧启动同步描述为历史。

2026-11-29空闲历史释放（已实现并验证）：后台线程结束，空槽或零命令局面已同步保存成功后，协调器释放worker旧增量Session与旧恢复文档。非空历史继续保留前缀缓存；不修改RuntimeState或历史。后台专项234/0、一万步全撤销19/0；细节见verification/long-session-soak.md最新追加。

2026-11-29继续摘要（已实现、专项验证）：CampaignStore.resume_summary只返回已验证的ok/error/index副本，以完整恢复文档摘要和当前关卡玩法身份/目录索引为缓存键；不保留可变Session。加载重置，后台join后内容变化会重新公共重放；真实restore_session始终完整恢复。主菜单仅显示继续信息时使用摘要，详见verification/resume-summary.md。

2026-11-29自动保存转为后台单写入事务，活跃/待处理快照各最多1；切关/退出/同步存档入口有等待屏障，失败脏快照可重试。文件协议仍为原版本，完整恢复和撤销不变。见[ADR-0008](decisions/0008-background-autosave.md)及[验证记录](verification/background-save.md)。


本轮展示边界：AppRoot统一逻辑UI尺寸，BoardView3D独立按物理显示尺寸设置SubViewport并用TextureRect显示，真实可见几何参与相机取景；同一CellSpace/45°方向不变。TutorialGuide只管当前页面展示，CommandPreview用完整公共命令的副本和真实事件生成路径，缓存副本隔离，不修改RuntimeState或历史；AutomaticRules只抽取magnetic_intents供提交和竞争可视化共用，不改规则版本/关卡身份。EditorDocument.cancel_stroke恢复笔前数据且不改旧历史；见ADR-0007与verification/ui-clarity.md。

2026-11-28自动事务：RuleEngine按automatic_mechanisms能力进入AutomaticRules；HeightRules执行基础动作，元素/重力、双槽胶、接触弹簧、同高磁吸、冰/传送循环至静稳。重复指纹或256轮预算拒绝并返回原态；危险结果同样拒绝。Power.collect在静稳成功后按最终位置执行，提交前纳入同一事务。RuntimeState新增automatic_consumed与spring_contacts，Codec/Session/公共命令恢复与求解使用同一权威态；显示、动画与物理不反推规则。初始化也静稳且0计数，Loader拒绝initial_error。

2026-11-28显式操作位：RuleEngine在explicit_controls下接收operate，StationRules验证真实站位并翻译为原机制动作，由HeightRules执行一次完整事务。Session保留原operate历史，Store/Witness/Solver共享该入口；UI不伪造actor位置、不直接修改棋盘，新版禁止原机关命令绕过站位。Loader严格stations校验；EditorDocument提供place_station/bind_station，草稿可未绑定、可玩文件必须完整。实际结果见verification/explicit-controls.md，正式旧关迁移仍待完成。

2026-11-28攀登切片已集成、验收中：HeightRules在contextual_climbing能力下直接解析move为普通位移/推动/一格攀登，UI不先执行失败推箱再补climb；LevelSolver只枚举公共move，不使用显式climb绕过。VoxelWorld派生ladder_entry/ladder_top，Loader/编辑草稿共享梯面约束，梯面静态数据参与内容hash；完整后果仍由原稳定结算/历史/恢复处理。旧定义保留旧语义。显式操作位/机关统一是后续切片，不能由本次规则变更推断实现。

2026-11-26粘胶增量：GlueRules在HeightRules私有事务内连接/解除，SpringRules整组预检提交；刚性组作为独立重力单元，位置仍唯一在boxes，glue_groups仅记录成员与固定锚点。全部进入快照/hash/命令恢复与求解。数据和13笔刷共用协议；第三章三图使用同一GamePage与Session，章节目录增至三章九关。见glue-design和verification/glue-chapter03。

2026-11-26弹簧/冰面增量：HeightRules在私有事务中调用SpringRules准备完整飞行，再IceRules延续本次水平运动，随后公共重力→危险→胜利；只在最终接受时交给GameSession历史。Loader、hash、命令恢复、公共求解与编辑器同步支持独立能力，视图只消费结果。详见verification/spring-ice.md。

状态：正式开发契约，待实现/验证；更新：2026-11-25；关联：REQ-001～016。

体素地图V0/V1已实施：CellSpace三维轴/边界、VoxelWorld体素/覆盖/占位/支撑查询、StateCodec全态编码、schema2→3适配、BoardView3D与第一章三关演示。V2a增加HeightRules纯数据事务，由RuleEngine按voxel_height路由；传统关不改变，见verification/v2a.md。详见 [实施方案](voxel-map-architecture.md) 与 [验证](verification/voxel-v1.md)。坍塌/危险、元素/完整编辑器仍待实现；下文全产品模块表是目标，不表示模块全部已交付。

2026-11-26增量：CampaignStore按目录派生章节信息，章末独立路由；EditorDocument持有编辑态与历史，EditorRepository负责受限JSON/备份/自定义成绩，EditorPage组合高度画布与只读BoardView，试玩使用独立GameSession/GamePage，LevelSolver只在公共规则上有预算搜索。当前闭环证据见verification/editor-v1.md，完整目标仍有未实现项。

## 1. 工具链与边界

现有project.godot声明Godot4.7及Mobile渲染；本机已实测4.7.2.stable.official.ed1daf0bf，导出模板一致性仍待发布阶段验证。使用有类型GDScript和原生场景/Control。没有物理推箱或运行时Python依赖；渲染器变更需测量记录。

所有基础/特殊关共用RuntimeState、apply_command、存储与重放，未来编辑器也使用同一规则。当前schema3/rules2子集与迁移定义在data-schema；mechanics及chapters-and-elements定义后续完整玩法。Skill是开发参考，游戏运行不可依赖工程外目录。

运行时只面向一个本地用户和一个输入上下文，不设计网络复制、房间/匹配、账号鉴权、广告SDK、远程配置或社区客户端。actor_id仅标识棋盘角色，session_id仅标识本地游玩实例，不是用户或网络会话。Profile是本地进度文件。所有运行必需资源随工程交付，禁止依赖远程字体/图片/求解API。

## 2. 模块和所有权

| 模块 | 状态/职责 |
| --- | --- |
| AppRouter | 页面、覆盖层和来源上下文；统一取消旧任务 |
| LevelRepository | 清单、草稿、自定义与回收索引，受控导入/导出 |
| LevelDefinition | 不可变多地图初始布局、身份、能力、资源和关联 |
| RuntimeState | 全图动态地形、实体/资源/机关、活动地图/角色、子图标记 |
| RuleEngine | 纯事务规则、合法命令、稳定化、胜利与可证明死局 |
| GameSession | 当前状态、模式、计数、命令序列、session_id/完成事件 |
| HistoryService | 成功命令前态及关键动作索引，跨地图统一历史 |
| BoardView | 当前地图节点、Tween、视口，随时可由状态重建 |
| InputController | 上下文、按键、重复计时、最多一个待执行方向 |
| EditorSession | 多图草稿、属性/链接工具、独立编辑历史与视口 |
| SolverService | 只读状态搜索、预算、任务token、见证重放 |
| GeneratorService | 固定版本/seed/模板候选、验证筛选，输出草稿 |
| ReplaySession | 只读回放、暂停/单步，不写进度 |
| SaveService/StorageService | 版本校验、恢复、串行原子写、备份与重试 |

依赖方向：UI→Router/Session→纯规则/库→Storage；Solver/Generator/Replay均调用同一规则，不反向依赖UI。纯规则不得读取场景树、输入、磁盘或显示坐标。只有必要的导航/库/持久化跨场景服务作为Autoload，活动关卡和编辑草稿不是全局巨型管理器。

## 3. 公共接口

| 接口 | 输入/输出契约 |
| --- | --- |
| validate_level | 定义→字段/格子错误、警告、能力列表 |
| build_initial_state | 不可变定义→独立全图状态并初始稳定化 |
| apply_command | 定义、状态、命令→accepted/reason/新态/events/计数增量/完成 |
| enumerate_commands | 当前状态→当前支持的全部合法动作，不漏道具/交互/切人/跨层 |
| undo/rewind_key_action | session→完整前态和各计数，不只恢复位置 |
| request_playtest | 草稿快照、返回token→独立session，不回写草稿/正式进度 |
| request_solve/generate | 定义或参数、预算、token→可取消句柄与报告 |
| replay_witness | 定义、commands→合法性、最终胜利、hash与计数 |
| save_document | 受控路径、验证数据→Result；失败不覆盖唯一有效文件 |

apply_move只作为move命令的便利包装，不形成独立规则实现。事件可含player_moved、box_pushed/pulled、terrain_changed、item_collected/used、skill_armed、gate_changed、goal_changed、actor_switched、map_entered/exited、completed。事件表现顺序不影响事务规则。

## 4. 事务、历史与异步

按mechanics的顺序校验→动作→拾取→控制器派生→门/目标稳定→不变量与胜利→历史/提交→表现与保存。整个事务失败零副作用。跨层进出同属一个成功命令，保存和求解只能看稳定态。

使用快照前态保证地形、资源、角色、子图等完整撤销，历史容量10,000成功命令。上限明确提示，仍可撤销/重开/离开；按压力测量可用增量/压缩实现同样行为，不能静默丢早期记录。恢复保存commands，从起点重放建立历史。

session/generation token防止旧动画、计时、求解或保存回调覆盖新局。相同存储路径串行化；编辑改变规则hash立即使旧见证/任务失效，纯改标题不失效。退出/重开/切图取消待输入，子图数据不因视图卸载丢失。

## 5. 能力表、求解和生成

固定能力注册表包括：ID/规则版本、依赖/组合限制、状态字段、命令枚举器、编辑面板/校验器、图形、搜索与重放支持、死局适用条件、测试样本。包含data-schema列出的全部正式能力，不加载用户脚本。

运行时使用分帧有限BFS起步，搜索键含所有影响未来动作的状态；非计数/非历史。找到解必须重放，只有完整支持并穷尽才可无解；超预算unknown，算法能力不足unsupported。复杂子图等允许自动搜索unsupported，但必须完整重放且作者能通过试玩见证发布；搜索不足不是省略游戏功能的理由。

传统角落剪枝遇pull/炸墙/目标移动等能力必须禁用或重新证明；同位置不同属性/库存/活动地图不能合并。默认只显示“已找到解”，不宣称最少推动。离线Python工具只能作为兼容能力明确的辅助，任何结果须本项目规则重放。

生成固定generator_version+seed+参数，单图基础/颜色模板，最多20候选/30秒，均可取消；结构→求解或逆构造证明→公共重放→重复hash/空洞过滤→作者选择。生成器使用独立任务状态，不写玩家进度；不伪装自动趣味评分。

## 6. 场景和资源

AppRoot包含页面与覆盖层。GamePage组合BoardView3D/HUD/Input：Control内用SubViewportContainer承载SubViewport/Node3D/Camera3D，固定体素GridMap，动态实体Mesh显示。未来EditorPage通过同一GameSession试玩；不得用碰撞或动画位置反推规则。墙体剖切、俯视和相机旋转只改显示。

语义资源映射覆盖全部机制；替换素材不改关卡JSON。子图切换只切显示，规则状态仍在整关session；根图在子图活动时冻结。对话框、预览、焦点和菜单均隔离输入。

## 7. 协作、检查与决策

主Agent管理公共接口、schema、项目配置、Router、能力清单和集成；规则Agent负责事务/状态/测试，编辑器Agent负责全对象创作，体验Agent负责表现/菜单/内容。文件单一归属，阶段结束独立审查，再做集成与完整体验验证；不因子任务报告完成就验收。

纯规则单元测试、服务与历史集成、UI真实体验、全关见证、跨层恢复、生成重现、独立导出和干净检出分层检查。只定义命令不代表工具已存在，所有执行输出必须真实。

正式技术取舍统一记录在decisions/0001-unified-baseline：纯状态/事件、统一JSON、命令事务、分帧有限搜索+见证、全态历史。后续重大变更追加ADR，从0002开始，保留影响与验证证据。

## 2026-11-26 材质事务增补

IceRules/PortalRules按glue_groups整体试算，GlueTimer在成功动作表面解析后、重力前递减并解组。ImpactRules仅提供破坏/飞行纯复制工具，不独立扣库存、计数、重力或胜利；HeightRules提交boxes与cell_overrides后刷新VoxelWorld，再完成统一重力和危险。所有后果仍归属于apply_command一次事务，失败不提交；完整规则见materials-integration.md。

2026-11-30 D1：同步_replay与begin_restore分帧任务共享RestoreJob，同步接口仍完整循环同一任务。AppRoot以屏幕弱引用和任务实例守卫移交，切页/取消/退出清任务；Esc由恢复页显式输入处理。任务按64命令/2ms软预算推进，约100ms更新进度，完整终校验与身份一致后才创建GamePage。启动load_all仍保持同步，D2未实现。后端45/0、实际图形1009/0；最终回归/导出状态见test-plan最新追加。


2026-11-30缓存移交（已实现、专项verified）：后台线程开始前owner将验证Session/身份键独占移交给worker，join后移回，包括写盘失败分支。运行期间owner为空，退出/切关原屏障不变。同步保存继续使用同一公共规则、命令前缀、最终状态指纹及计数；仅复用已验证的前缀，不跳过验证。重开/完整撤销同步成功后释放缓存。详见verification/save-cache-handoff.md。
## 2026-11-30 经典模式

AppRoot在主线Store和按需加载的Classic Store之间切换；两个目录共用CampaignStore、GameSession和GamePage，无第二套运行规则。经典Store使用独立user://classic_boxworld命名空间，主线目录维持17关。AppRoot切换前同步保存并等待后台线程，随后为当前Store建立独占后台保存协调器；全局设置始终由主线Store负责，保存失败也受导航/退出屏障保护。经典目录每页20关、5页，显示与导航由AppRoot负责。公共schema3箱子上限增至64以覆盖历史46箱地图，仍受文件、地图、坐标及合法占用校验约束。
