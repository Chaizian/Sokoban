# 统一数据协议：体素运行时

## 设置协议v2（2026-11-29，已实现）

设置独立于关卡协议；schema_version由1升为2，严格保留原free_select、reduce_motion、window_mode、master_volume，并新增以下字段：

| 字段 | 类型与合法值 | 默认 |
| --- | --- | --- |
| sfx_volume | 数值，0～1 | 1.0 |
| window_size | auto / 960x540 / 1280x720 / 1600x900 / 1920x1080 | auto |

合法旧v1设置读取时补齐上述默认值，不覆盖原有偏好；原v1文件可保留为有效备份。未知高版本及非法音量/尺寸拒绝写入。auto保留当前窗口尺寸，全屏时禁用尺寸选择。合法v2例：`{"schema_version":2,"free_select":false,"reduce_motion":false,"window_mode":"windowed","master_volume":1.0,"sfx_volume":0.5,"window_size":"1280x720"}`；sfx_volume=-1或window_size="8K"为非法。验证入口tests/settings_menu_v2.gd及test_campaign_store.gd。

2026-11-29自动保存转为后台单写入事务，活跃/待处理快照各最多1；切关/退出/同步存档入口有等待屏障，失败脏快照可重试。文件协议仍为原版本，完整恢复和撤销不变。见[ADR-0008](decisions/0008-background-autosave.md)及[验证记录](verification/background-save.md)。


2026-11-28自动机关协议（已实现，验证进行中）：schema3/rules_version2不变；`automatic_mechanisms`作为最后能力后缀，依赖`contextual_climbing`，与`explicit_controls`互斥。新建草稿默认自动；旧定义不静默升级。第二至四章正式关revision3，历史revision2保存在tests/fixtures/chapter0N_revision2；内容身份含自动规则签名，旧成绩/恢复不套入新版。

| 字段 | 自动模式约束 |
| --- | --- |
| stations | 必填数组，只接受wall_bomb爆破点；公共operate直接执行，其他机关无站位 |
| glue.mode | bond或split；无turns字段；分别一次性，不能固定胶/限回合胶 |
| 双槽 | 从position向direction一格为首槽，再沿顺时针垂直方向一格为次槽；不接收自定义slots字段 |
| magnet.mode/range | 仅attract；range可选整数1～12，缺省3；同高最近金属，玩家不屏蔽射线但占位阻挡运输 |
| 公共命令 | move或爆破点operate；不能直接spring/glue/magnet/climb/activate_power绕过规则 |
| RuntimeState.automatic_consumed | 排序的机关ID字符串数组；耗尽胶合/拆胶面，必须完整撤销与恢复 |
| RuntimeState.spring_contacts | 接触周期字典；与全部实体、地形覆盖、组合、计数一并保存/恢复 |
| initial_error | 非法自动初态的拒绝原因；Loader拒绝发布，不能当正常静稳局面 |

自动初态先静稳且0动作；命令的基础行为与全部后续连锁组成单一事务。循环/预算、坑/岩浆/压人等危险结果拒绝，原局面、库存、计数及历史保持。重箱有补给时成功推动才自动消耗，不能以攀登或失败输入扣除。

合法机关例：`{"id":"splitter","kind":"glue","map_id":"main","position":[6,4,0],"direction":"U","mode":"split"}`；需合法锚体、槽位与支撑。合法完整图见data/demos/automatic_mechanisms_demo.json。非法例：自动能力同时带explicit_controls、磁体mode=repel、range=0、胶带turns=2、自动站位action=spring；严格Loader与草稿恢复均拒绝。下方显式控制章节保留为旧格式兼容说明。

2026-11-28第二章c02_01～03正式revision2：追加contextual_climbing/explicit_controls，原稳定ID及初始几何不变，见证改为move/operate；第二关固定detonator。内容hash变化使旧最佳/旧恢复不适用于新版；profile保留旧记录、加载不改写原文件，提示新版需重挑战。历史JSON/见证在tests/fixtures/chapter02_revision1用于兼容回归。未修改章节保持原身份，第三/四章不属于本次迁移。

2026-11-28显式操作位增补：`explicit_controls`为最后后缀，依赖contextual_climbing。顶层stations必填数组0～64；每项基础字段id/map_id/position/action，ID全局唯一，站位同图同格唯一，整数三维坐标；action为spring/glue/magnet/wall_bomb/power_push。前三者另需target_id绑定同类型机关；爆破另需target_position绑定breakable；强化禁止额外目标字段。方向目标须同高相邻，站位须可站立且可玩关有固定安全支撑。合法例：`{"id":"detonator","map_id":"main","position":[1,2,0],"action":"wall_bomb","target_position":[2,2,0]}`，还需实际地形与能力匹配；完整例data/demos/explicit_controls_demo.json。非法例为重复站位、错误action、类型错配、跨层/远程目标、未知字段；草稿允许尚未绑定，发布必须完整。公共命令`{"type":"operate","station_id":"detonator"}`进入历史与见证；原直接机关命令在新能力下拒绝。旧定义保持旧身份，不能由新字段存在推断已经迁移。实际证据verification/explicit-controls.md。

2026-11-28新增`contextual_climbing`：schema3/rules2不变，能力位于所有既有后缀（包括power_resources）之后，必须有voxel_height。新建图默认采用；旧定义不自动升级，既有内容hash/显式climb语义不变。新版move在规则层统一判定推/登，显式climb拒绝；具体边界见[攀登契约](contextual-climbing.md)。实现已集成、完整验收进行中。

| 字段 | 类型与限制 | 语义 |
| --- | --- | --- |
| ladders | 新能力必填数组，0～64项；旧能力禁止携带 | 静态定义，不复制进每步历史 |
| ladders[].id | 与全关对象唯一的合法稳定ID | 参与内容身份 |
| map_id | 当前合法地图ID | 本切片单图 |
| position | 墙体格整数[x,y,h] | 必须附着wall，顶部在界内且没有体素占用 |
| direction | U/D/L/R | 从角色入口格朝墙体的方向，不是镜头方向 |

合法片段：`"ladders":[{"id":"ladder_1","map_id":"main","position":[4,3,0],"direction":"U"}]`，还需在地图[4,3,0]有wall，入口[4,4,0]和顶面[4,3,1]在界内。完整合法示例data/demos/contextual_climbing_demo.json。

非法例：direction为`"N"`、position附着stone、重复ID/梯面、顶面被体素封住、缺失ladders或能力顺序错误均拒绝。合法几何不保证路线可达；必要登顶与返回仍须见证/试玩。墙梯授权顶面正上方可走，其他墙顶仍禁入；梯面方向变化改变内容hash，不能复用旧成绩/续玩身份。

2026-11-27重量增量：weighted_boxes位于magnetic_tools等既有后缀之后、tagged_goals之前，顺序/重复严格校验。boxes[].weight与actors[].base_strength均为整数1/2，无能力只允许1；布尔、小数、任意其他值拒绝。静态质量/力量不复制进历史，启用能力的内容hash增加规则语义；旧十二关身份不变。合法完整例data/demos/weighted_boxes_demo.json，契约weighted-boxes.md。

2026-11-27标签增量：tagged_goals为既有能力列表最后的独立后缀，允许传统与高度/元素/磁力子集。完整合法JSON为data/demos/tagged_goals_demo.json，合法/非法片段及规则见tagged-goals.md。

| 字段 | 类型与限制 | 兼容行为 |
| --- | --- | --- |
| required_features末尾 | tagged_goals字符串，至多一次 | 不声明时仅允许neutral |
| boxes[].tag | 必填neutral/circle/triangle/square字符串 | 静态属性，不复制进历史 |
| goals[].accept_tag | 必填同一枚举 | 精确配对，中性非通配 |
| 每标签数量 | 可玩关箱数等于目标数 | 草稿允许暂时不平衡，非法枚举始终拒绝 |

schema3/rules2及存档版本不变，仅启用能力的内容hash增加规则语义。十二关旧身份由TAG前冻结源码独立生成baseline后逐项核对。几何初始满但错配可合法，真正初始全部匹配仍拒绝；状态/方向/同步目标不包含于本切片。

2026-11-27第四章接入：Catalog仍schema2，追加c04章及c04_01～03，依赖c03_03→c04_01→c04_02；旧九关JSON/ID/hash不变。Profile/Resume版本和重放校验不变，正式ID与chapter04_*_preview互不兑换成绩/恢复。规范与验收见chapter04-campaign.md，当前回归进行中。

2026-11-26增量：spring_walls、ice_floors为原有合法高度能力前缀后的独立可选后缀，按此顺序；features可混合spring（锚点，1～16）与ice（站立格，1～256），其精确字段/互斥/支撑见spring-design.md与ice-design.md。同一schema3/rules2，公共动作含spring，旧六关身份不改。实现/证据见verification/spring-ice.md。

状态：V0/V1、V2a高度及V2b支撑破坏/落石/定向喷流子集已实现；2026-11-26。当前关卡schema3 / sokoban / rules_version2，单图单角色，新增机制均显式能力启用。撞击破坏、岩浆地面、其他材质/元素仍待实现。

## 1. 版本与导入

墙顶修正：高度关中wall是阻挡物，不是角色可站立台地；角色不能攀上、横向进入或出生在墙顶，从高处落至墙顶视为非法落点失败，可撤销。stone台地、箱子、落石继续允许攀上。wall仍为实心，可承载箱子/落石。该语义加入高度关content_hash，旧高度关续玩/成绩不会直接套用到新规则；第一章传统能力hash不变。默认简化显示改为墙脚禁行占地与边线；台地及实际承载箱/石块的局部支撑保留真实高度。B可切换完整墙高，无大面积透明墙面。

### 编辑器与本地自定义文件（2026-11-26）

- 草稿保存同一schema3定义，但允许任务数量/支撑等未完成状态；恢复前仍校验字段类型、ID、坐标/尺寸和数量上限。草稿不能直接当作已验证可玩关卡，保存前也进行恢复结构预检。
- 可玩自定义关卡经完整Loader校验，保存在custom_levels/levels/<合法ID>.json；导出仍是同一协议。相同ID不同内容在UI先确认覆盖或另存新ID。列表没有完成证据时标记可解性未知，求解见证尚不持久化。
- 自定义成绩为独立schema1/rules2，source=custom；文件名是(ID＋内容hash)的SHA256，不拼接外来路径。字段为level_id、level_hash、best_actions/moves/pushes、latest_actions/moves/pushes及used_hint，连同版本/source共12字段。各计数为0～10000整数，动作至少1、push≤move≤action、best≤latest；写入前用公共Session重放命令并核对最终hash。
- 内置Profile仍为schema2/source=builtin，自定义成绩不解锁内置关卡。自定义布局变化后不沿用旧hash成绩，独立进程会恢复相同ID/hash的有效最佳记录。
- 临时写入、flush检查、有效备份和替换适用于草稿/关卡/成绩；坏主文件单独归档，不能覆盖有效备份。更高schema或rules_version以及其他ruleset拒绝覆盖。草稿可从备份恢复，回收目录不计入可玩列表。
- Catalog运行条目新增chapter_id/chapter_title/chapter_number派生信息，不进入关卡定义、状态hash或成绩。目录仍schema2，按chapters列表顺序展开，章末由相邻条目章节边界判定。

V2b-3契约（2026-11-26，本轮实现）：falling_rocks能力链追加hazard_jets，必填hazards为1～16条`{id,map_id,position,direction,range}`，ID全局唯一，direction为UDLR，range为1～24整数。喷口锚定同格固定wall/stone，喷口本格不危险且不能作为攀爬支撑；角色初始触险非法。危险从源邻格沿同高传播到范围/边界或首个固定体素、可破坏块、箱子、石块之前；角色不阻挡喷流。危险场只读派生，不入状态/历史；重力后重算危险再判断失败/胜利，失败优先。旧能力身份不改；规则范围仍不含岩浆地面/液体。记录见verification/v2b-jets.md。

V2b-2契约（2026-11-26，本轮实现）：在V2b-1能力链末尾增加`falling_rocks`；该能力必填rocks数组，1～64个`{id,map_id,position}`对象，位置为整数[x,y,h]，ID与全关实体唯一，初始有支撑且不得重叠。其他能力不能携带该字段。运行态增加rocks的ID→Vector3i表，静态定义不随落下改变。石块不可推动、不可炸毁，不计箱目标，可承载箱子/角色/其他石块；重力与其他动态实体统一结算，所有位置进入状态hash/历史/恢复。该能力规则进入内容hash，旧能力规则/hash不改。正式验证见verification/v2b-rocks.md；撞击破坏和危险仍未实现。

V2b-1增量（2026-11-26）：`["voxel_grid","voxel_height","voxel_collapse"]`显式启用可破坏支撑。新增体素breakable，不能放于水平边框；固定stone/wall不受炸墙影响。此能力允许initial_inventory中wall_bomb为0～9，power_charge仍为0。运行态另存inventory；wall_bomb方向命令消耗一次道具，action/item_use各加1，角色不移动；实际消失格记录在cell_overrides，随后按高度规则结算箱子落下。旧能力的状态与内容身份保持不变。当前仍不支持可坠落石块结构或危险机关，不代表完整坍塌系统。

| 文档 | 当前版本 | 处理 |
| --- | --- | --- |
| 新关卡 | schema3、rules_version2 | 原生体素定义 |
| 旧基础关 | schema2、rules_version1 | LegacyLevelAdapter先严格校验，再单向转换至schema3；不写回源文件 |
| Catalog | schema2 | chapters有序列表，条目id/path/requires；进度不写目录 |
| Resume | schema3、rules_version2 | 命令重放、计数与完整状态hash校验 |
| Profile | schema2 | 保留旧完成记录，新记录按内容身份隔离 |
| Settings | schema1 | 与地图版本独立 |

未知版本/字段/能力拒绝，不静默降级。UTF-8 JSON，文件≤1MiB；ID为[a-z0-9_-]{1,64}并全关唯一；标题1～40字符。坐标与尺寸均为精确整数，浮点小数不截断。

## 2. 当前唯一LevelDefinition

根必填：schema_version、ruleset、rules_version、id、revision、title、required_features、root_map_id、maps、actors、active_actor_id、boxes、goals、features、gates、pickups、containers、initial_inventory。

可选metadata为描述对象；generation/witness为来源/见证载体，不自动代表通过验证，当前目录中的实测证据保存在测试数据与报告。旧见证转换时清除，必须重新重放/hash后才能签发。

| 字段 | 当前支持格式 |
| --- | --- |
| schema_version/ruleset/rules_version | 3 / sokoban / 2 |
| id/revision/title | 稳定ID、正整数revision、显示标题 |
| required_features | 传统关为["voxel_grid"]；高度关为["voxel_grid", "voxel_height"]；其他组合拒绝 |
| root_map_id | 指向唯一地图 |
| maps | 1项：id、bounds、voxels |
| bounds | width/depth为4～24；min_h为-12～0；height为4～12，h范围[min_h,min_h+height) |
| voxels | position=[x,y,h]、kind=stone或wall；无重复位置；不输出空气 |
| actors | 1项：id/map_id/position、base_strength=1、abilities=[] |
| active_actor_id | 唯一角色ID |
| boxes | 1～12项：id/map_id/position、tag=neutral、weight=1、handles=[] |
| goals | 数量等于boxes：id/map_id/position、accept_tag=neutral |
| features | spring/ice/portal独立能力对应的受限对象数组，字段见各机制设计；无能力时必须为空 |
| gates/pickups/containers | 当前均为空数组，非空明确拒绝 |
| initial_inventory | 唯一角色ID→wall_bomb=0、power_charge=0 |

角色/箱子不能与实心格或彼此重叠；目标可与角色/箱子重叠，但必须有固定支撑面。角色/箱初态须有固定体素或箱子支撑；整关不能初始已经全部归位。固定地形允许三维摆放，攀上/落下仅在voxel_height启用，不能据此改变第一章。

位置为逻辑[x,y,h]，h向上；Godot显示中心Vector3(x+0.5,h+0.5,y+0.5)。第一章地板h=-1、角色/箱/目标h=0，墙占h=0/1。box顶面在其底面高度+1；当前只支持同高度水平推动，目标格与推后格都须有支撑，不能在本章推入空洞。

格式示例片段（非完整可运行关卡）：

```json
{
  "id": "main",
  "bounds": {"width": 11, "depth": 9, "min_h": -1, "height": 6},
  "voxels": [
    {"position": [0, 0, -1], "kind": "stone"},
    {"position": [0, 0, 0], "kind": "wall"},
    {"position": [0, 0, 1], "kind": "wall"}
  ]
}
```

完整合法样本为data/levels/c01_01.json～c01_03.json。原docs/chapter01/*.json和data/levels/c1_*.json保留为schema2导入/回归样本，不列入新章节目录。

## 3. RuntimeState与事务

权威态包含actors/boxes（ID→Vector3i）、active_map_id、active_actor_id、cell_overrides、level_hash、status、completed、failed与action_count/move_count/push_count/pull_count/item_use_count。高度关支持坠出下界/落物砸人后的failed与status=failed；传统关仍只有playing/completed。危险喷流和破坏坍塌尚未实现。

### V2a能力增量

- 保持schema3/rules2，增加显式voxel_height；传统定义、内容hash和命令结果不变。该能力是首次发布的新子集；旧引擎按未知能力拒绝新关，不会静默运行。
- 新命令`{"type":"climb","direction":"U|D|L|R"}`：邻格顶面有固定或箱子支撑、上移路径和落脚格空闲时，角色横移一格并升一格。普通move不自动攀爬，不能将箱子推上台阶。
- 每条成功命令先移动/推动，再按起始高度、ID排序，自下而上结算垂直重力；落到固定体素或箱顶停住。被动落下不额外计数。攀上action/move各+1，手动推动另push+1。
- 带人/箱的底箱不能推动；落物遇角色或落出下界为有效失败事务，失败优先于胜利。失败态保留终止时的位置，允许撤销/重开；不保存动画中间帧。
- Resume命令结构接受move/climb，但仍须通过关卡能力、逐命令重放、计数和完整状态hash校验。首个高度演示不加入正式目录，不占用主线恢复槽；持久化能力由独立测试目录验证。

cell_overrides为map_id→(Vector3i→air/stone/wall)。air覆盖表示移除；没有覆盖项表示读取不可变基底。当前没有玩家改地形命令，该结构已供空间查询/hash/快照验证，不能在UI随意改它。

VoxelWorld按每次查询构造派生PackedInt32Array缓存，不进入state、历史或文件。下标((h-min_h)*depth+y)*width+x；箱子和角色占位仍按三维格分别查询。绘制、切镜头、墙体剖切均不回写权威态。

当前命令仅{type:"move", direction:"U"/"D"/"L"/"R"}，方向为世界方向，不存屏幕按键。合法命令原子提交，move/action各+1；推箱另push+1。失败命令无状态、计数或历史副作用；不能推箱链、不能推承载其他实体的箱。返回key_action供历史定位，目前推动为关键动作。

History保存成功命令前的纯动态态，最多10,000；定义不变，缓存不保存。undo恢复完整前态并同步截断命令；重开重建初态。新增动态Resource之前必须定义独立复制语义，不依赖引用浅拷贝。

## 4. hash、见证与恢复

StateCodec统一规范JSON：字典键排序，带ID的实体集合按ID，固定体素/覆盖记录按h/y/x；命令序列保持原顺序，整数无小数，Vector3i编码为三元数组。level_hash排除id/revision/title/metadata/generation/witness，包含全部规则字段和当前体素规则表；改美术或描述不改变规则身份。

state_hash为规范化完整权威态的SHA-256，包含level_hash与计数；胶、元素或设备未来加入时须一并纳入。搜索键未来单独定义，不能直接拿包含动作计数的state_hash去合并搜索状态。

Resume必填schema_version/source/level_id/level_hash/rules_version/commands/final_state_hash/used_hint与五项计数；source当前为builtin。空槽为{schema_version:3,empty:true}。commands≤10,000，重放每条必须合法，不允许提前完成后还有动作，末态/hash/计数一致才整体恢复；不播中间动画或重复发成绩。

当前恢复槽只保存未完成会话；通关写Profile后清槽。结算撤销重建活动恢复槽，但已获成绩不回收。保存失败保留待写Profile/Settings/Resume快照，不能被撤销后的当前状态掩盖。

Profile记录source+level_id+level_hash，含ever_completed、独立best_actions/best_moves/best_pushes与latest_run各计数/提示/日期。最佳值可来自不同局，不合成一条虚构解。原c1_*完成记录不解锁新的c01_*；内容改变的同ID成绩仍保留旧身份。

第一章独立二维oracle记录111个有效命令的逐步位置与胜利时点；新体素与schema2导入路径都与其比较，不只核对最后截图或步数。见tests/test_chapter01_voxel.gd。

## 5. 文件保护与旧存档

本地目录为user://下profile.json/settings.json/resume.json；测试使用工作区外于工程的隔离目录，不覆盖玩家档案。存档文档≤4MiB，写入tmp→回读/结构/内容验证→备份上次有效主档→替换；任何步骤失败均返回错误。

Resume2是旧规则槽，加载提示不可恢复；写入新槽前将原始字节保留为resume-v2.json。同名保留文件已有不同内容时，用摘要区分的名称另存；备份路径被占或验证失败则禁止覆盖。未知未来主档/备份仍保护，不当作旧版迁移或覆盖。

旧schema2关卡导入先按旧格式校验；所有平面格h=-1铺地，#在h=0/1生成墙，实体位置增加h=0，能力变为voxel_grid，移除旧witness。源文件、旧进度和旧hash不就地改写；新规则见证需要重新重放。

## 6. 后续正式能力的协议增补边界

五章与EX-001～012的正式功能范围保留，当前加载器会拒绝未支持能力。实施V2～V4前在本文件扩展字段与版本契约、校验、测试样本和新验收，而非放进metadata绕过校验。

- 高度/坍塌：动态石块、可破坏支撑、支撑/重力稳定、failed状态与原因。
- 材质/胶：固定规则ID、面朝向、组合成员/连接边/寿命、质量与扫掠；固定地图、动态实体、派生组分开。
- 移动驱动：弹簧射程与承载、冰面、传送配对、磁场/水道范围及冲突策略；不能依赖显示帧。
- 元素/机关：显式反应表、电路/控制器、库存/目标变体与完整动态地形。
- 状态目标：最后进入方向、逻辑到达批次与同步组状态；相机朝向与动画时间不参与判定。
- 双角色/子图：map_id与高度h分开，容器根图冻结、返回上下文和整关历史仍须实现。
- 编辑/生成/解法：同一协议、纯数据导入、严格容量/关联校验；生成与求解明确支持能力、预算与取消。当前无完整编辑器或运行时生成器。

上述后续规则语义以mechanics-expansion.md与chapters-and-elements.md为依据。单图单角色、三类体素与普通箱是当前演示实现边界，不是最终产品裁剪。


## 2026-11-26：地面机关与可交换解法

原合法高度能力前缀之后依次可选spring_walls、ice_floors、portal_tiles；不能重复、乱序或省略voxel_height。无需为了使用传送强行配置弹簧/冰/落石。features分别1～16弹簧、1～256冰面、2～16传送端点（按类型与能力一致），每pair恰好两端。精确字段和非法示例见对应机制设计及test_*_data。

witness是可选受限证明载体，不因文件存在就可信。结构为`{schema_version:1,rules_version:2,level_hash,commands,final_state_hash}`；两个hash为64位小写十六进制，commands为1～10000个精确`{type,direction}`，type当前move/climb/wall_bomb/spring，direction为UDLR。禁止多余字段、非法命令、失败中态、提前完成后的剩余命令或最终未完成。验证使用公共GameSession从初态完整重放并核对全部末态hash；预算2秒、每32条让帧，可取消，超时/取消是unknown。

见证不参与关卡规则hash；标题变化仍可用，布局/机关参数变化即失效。导入时只解析纯数据，不执行脚本；点击验证通过后才可回放，保存/导出只附带当前布局已验证的证明。编辑草稿与证明缓存分开；回放独立只读会话，不记录内置/自定义成绩。无见证或无效见证不等于关卡无解，也不影响原草稿。


## 2026-11-26粘胶增量

glue_boxes为独立末尾能力后缀，features新增kind=glue、direction、mode=bond/anchor（1～16项，锚固定wall/stone，互斥占位）。精确规则见glue-design.md。初始JSON禁止预置glue_groups；运行态由公开glue命令生成有序成员/锚点字典，与boxes位置一起进入hash和撤销。命令白名单、存档重放、求解和解法验证同步新增glue；旧无胶关卡hash/状态不改变。当前目录schema2增加c03三条有序依赖，旧完成记录按稳定ID/hash保留。

## 2026-11-26 材质联动增补（AC-082～086）

胶features可选turns：整数0～9，省略/0持续，正数创建运行组turns_left；负数、小数、布尔、字符串或超限拒绝。合法示例：`{"id":"glue_1","kind":"glue","map_id":"main","position":[2,1,1],"direction":"D","mode":"bond","turns":3}`。非法：`"turns":1.5`。初态仍不能预置外部glue_groups。

impact_breaking为能力列表最后可选后缀，依赖voxel_collapse，不引入新体素字段；只配置它而无坍塌前置非法。持续胶运行组格式不变，定时组额外带turns_left整数。计时、组合表面规则与条件hash修订见materials-integration.md。旧混合胶关旧hash的恢复/成绩不能直接复用，文件保留；新见证必须公共重放验证。

## 2026-11-27 水元素首切片

water_elements为最后可选能力后缀（impact_breaking之后），依赖voxel_height。boxes.element为可选字符串none/water，无该能力禁止该字段；不接受火/冰/电冒充已实现。maps.voxels.kind新增lava，仅该能力下合法。lava实体占位承重、顶面危险，不能与出生占用交叠；初始顶面危险拒绝。合法箱示例在普通完整箱字段上追加`"element":"water"`；非法`"element":"fire"`、`"element":true`。冷却写cell_overrides=stone，源箱仍有原ID和element，见water-elements.md。无该能力关的字段/hash保持，元素规则条件hash防止旧见证错误复用。

## 2026-11-27 火融冰协议增补（实现中）

fire_elements为water_elements之后最后可选后缀，可省water，依赖voxel_height。箱element=fire须fire能力，水元素仍须water能力；frost体素是可融冰障，fire能力下合法。普通冰面features.kind=ice不受火融冰规则影响，避免静态滑行表面与可融实体混淆。frost通过cell_overrides=air消失，动态结果不能回写原始关卡。初态不执行反应，验证占用/支撑后进入运行；条件规则hash区分火反应，旧无火关身份不变。字段上限不放宽。具体实现与证据以fire-elements.md和verification/fire-elements.md为准。

## 2026-11-27 冰元素增补

ice_elements为fire_elements之后末尾后缀，依赖voxel_height；box.element新增ice，须有此能力。terrain pond/glacier只在ice_elements合法，容量不变。pond是作者固定危险顶面水格，glacier冻结后安全且滑行，非连续流体。运行态转换写cell_overrides，初态不自动转换。火冰同一thermal格相消，动态冻面无需静态ice feature；旧无ice_elements规则身份不改变。合法/非法样例与往返见test_freeze_data/editor，行为见freeze-elements.md。

## 2026-11-27 电路方案撤销

用户改为磁力相关机制，electric_elements及electric_power/receiver/conductor仅为撤销草案，不是支持协议。已恢复上一版冰元素运行代码。磁力数据尚未实现，设计见magnet-design.md；不接收电路关卡或宣称兼容。

## 2026-11-27 主动磁力协议（实现中）

magnetic_tools位于ice_elements之后的末尾能力后缀，可省之前元素能力，依赖voxel_height。箱material可选wood/metal，仅磁力能力下允许；材质与element/目标tag分开。features新增magnet，精确字段id/kind/map_id/position/direction/mode，mode为attract/repel，固定射程3，不接收range。机关须锚在wall/stone，与其他机关互斥，数量1～16。命令`{"type":"magnet","direction":"U"}`选择玩家上方磁体，作用轴读机关direction，不能混淆。未知模式/材质/能力次序拒绝，失败动作不改态。新规则条件hash，旧无能力关保持；具体实现与测试见magnet-design.md及verification/magnet.md。

2026-11-27编辑器范围修正：为了与第四章低槽数据兼容，编辑文档最低min_h允许-2（此前-1），最高站立范围仍到4、每图height最多6；这仅统一创作/草稿边界，不更改公共规则、schema版本或已有内容hash。默认新建min_h仍-1。
# 2026-11-30 经典模式增补

状态：已实现、专项已验证。BoxWorld使用同一schema3/rules2/voxel_grid协议，独立目录data/levels/boxworld_catalog.json；稳定ID为boxworld_001～boxworld_100，全部requires为空，保持历史编号。schema3箱子上限从12增至64，以覆盖最多46箱的经典地图；仍要求箱目标数量相等，旧schema2导入限制不变。规则与存档版本不变，已有内容hash不变。

经典存档位于user://classic_boxworld/，沿用原profile/resume事务与校验，主线文件位置不变；全局设置仍由主目录settings.json负责。切换模式先完成保存/线程屏障，恢复只在当前模式目录中查找。证据见verification/boxworld.md。
