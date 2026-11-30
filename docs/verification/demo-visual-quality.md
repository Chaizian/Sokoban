# DEMO-POLISH-VISUAL：显示层质感检查

状态：已实现，指定GPU样张已验证；完整产品验收仍待验证。更新：2026-11-29。
基线：HEAD d82bab5 + 共享工作树 UIv2；执行者：Codex。关联：任务 DEMO-POLISH-VISUAL、项目美术可读性要求、art-direction、voxel-layout-standard；不另分配产品AC编号。

## 改动与理由

仅修改 board_view_3d.gd、voxel_asset_factory.gd，新增 tests/demo_visual_quality.gd 与本文。其他Agent的已有更改未覆盖，无提交/推送。

实看修改前 c02_02/c04_03 的GPU截图后，发现强环境光压平侧面、阴影边缘颗粒明显。环境光0.65→0.46、暖主光1.35→1.10，补充0.22冷色无阴影方向光；增加一个节点，不增加网格。阴影使用两级联、60单位范围、blur=1.5，保留接触与高差投影。曾试单幅正交阴影，截图发现漏影，已经撤回该试验。最终阴影仍有细颗粒，不能宣称完全消除锯齿。

箱底同色加深0.14→0.28，强化接地边；金属roughness 0.38→0.48、metallic 0.65→0.35，降低无反射环境下的黑面风险。现有顶盖、包角和顶部图标不改几何。4× MSAA与原生分辨率视口保持；不叠加昂贵后处理、SSAO、贴图或轮廓通道。相机45°/10°、CellSpace、地图和规则均未改，边界仍沿用简洁轮廓。

来源为项目原创原生几何/材质代码，无新增第三方素材；栅格素材报告不适用。采用 game-implement 及必读 references/principles、project-profile、question-format；create-game-assets 的一致性/原生验证、game-feel 的显示不写规则、performance-optimization 的实际采样与不外推原则。本任务不添加动画或新的反馈系统。

## 实际命令与结果

工作目录 D:/库洛笔试。引擎 `--version`：4.7.2.stable.official.ed1daf0bf，退出0。以下命令均使用 D3D12 / Mobile / NVIDIA GeForce RTX 3050 Ti Laptop GPU，没有切渲染器、全局导入或全回归。

```powershell
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --script res://tests/demo_visual_quality.gd --disable-vsync --max-fps 0 -- --before
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --script res://tests/demo_visual_quality.gd --log-file D:/库洛笔试/.dev-logs/demo-visual-after-1280.log --disable-vsync --max-fps 0
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --script res://tests/demo_visual_quality.gd --log-file D:/库洛笔试/.dev-logs/demo-visual-after-960.log --disable-vsync --max-fps 0 -- --minimum
& D:/godot/Godot_v4.7.2-stable_win64_console.exe --path D:/库洛笔试/库洛推箱子 --script res://tests/assets_visual_smoke.gd --log-file D:/库洛笔试/.dev-logs/demo-visual-assets.log
```

上述命令退出码均0。独立测试每次 `DEMO_VISUAL failures=0`：载入正式三图、显示前后完整状态指纹不变、默认相机和剖切保持、4× MSAA、60帧闲置节点数稳定、截图写入成功。素材测试 `ASSET_VISUAL checks=45 failures=0`，覆盖12种组合的几何预算、公共体积和顶部图标命名。没有把117入口当作本次重新运行的结果。

日志仍有 `ERROR: Failed to read the root certificate store`（Windows环境证书读取）；首次before另有默认user日志路径写入失败，后续指定独立日志路径已避免。没有观察到 SCRIPT ERROR；不能将整份日志称为零ERROR。

## 实测样本

每图预热30帧，随后60个process_frame间隔，用Time.get_ticks_usec取毫秒。关闭VSync及帧率上限；这是共享电脑上一次短样本的引擎帧间隔，**不是GPU计时，也不外推FPS、性能提升或发布版达标**。节点为Board子树，不含根Window；网格节点不含GridMap内部实例。

| 阶段/窗口 | 地图 | 节点/网格节点 | mean / p95 / max 毫秒 |
| --- | --- | --- | --- |
| before 1280×720 | c01_01 | 214/164 | 1.273 / 2.685 / 6.226 |
| before 1280×720 | c02_02 | 187/147 | 0.735 / 1.227 / 3.497 |
| before 1280×720 | c04_03 | 226/161 | 1.119 / 3.471 / 6.462 |
| after 1280×720 | c01_01 | 215/164 | 1.474 / 2.271 / 2.851 |
| after 1280×720 | c02_02 | 188/147 | 0.735 / 1.329 / 3.448 |
| after 1280×720 | c04_03 | 227/161 | 0.906 / 1.558 / 4.705 |
| after 960×540 | c01_01 | 215/164 | 1.322 / 4.302 / 5.390 |
| after 960×540 | c02_02 | 188/147 | 0.961 / 2.474 / 5.900 |
| after 960×540 | c04_03 | 227/161 | 0.865 / 1.859 / 6.716 |

## 图片检查与限制

实际查看六张最终三图双尺寸样张：平面货箱/目标轮廓可辨；多高度图左上平台、台阶及前景开放区域保留；元素图雪花顶标、木箱顶标与水域仍能区分。960下小字与水域符号重叠仍存在，属于已有显示问题，未跨越game_page所有权处理。元素初态有箱体互相遮挡，未声称所有局面均无遮挡。截图是独立Board全窗展示，**不是整合HUD后的有效棋盘面积验收**。

图片与日志在工程外 `.dev-logs/`，不作为源码资源：

- `demo-visual-before-{c01_01,c02_02,c04_03}-1280.png`
- `demo-visual-after-{c01_01,c02_02,c04_03}-{1280,960}.png`
- `demo-visual-after-1280.log`、`demo-visual-after-960.log`、`demo-visual-assets.log`

verified：指定GPU三图双尺寸初态、状态隔离、节点数量、资产预算与兼容名称。inferred：补光提升背光面可读性，加深底座强化接地感。needs validation：真人首次辨识、HUD集成、运动/堆叠/终态、最大地图和相机旋转阴影覆盖、独立导出及其他GPU。新增无阴影方向光仍有逐像素照明成本；短样本不能证明低端硬件性能，无明确瓶颈证据不作更多优化。

主Agent恢复入口：复查这四个文件diff，将此记录链接到其拥有的docs/tasks.md/test-plan.md，并在game_page集成后复用上述命令及完整HUD体验验证。本任务未修改共享进度文档。
