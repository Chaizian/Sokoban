# 资源来源与占位美术

2026-11-30新增第三方关卡BoxWorld100关：地图、来源归档SHA256、复刻数据差异见boxworld/source.json；验证和解法来源见verification/boxworld.md。关卡归属Thinking Rabbit历史集合，收录程序为Jeng-Long Jiang的BoxWorld，数据静态取自Nenad Rakocevic的Re-Box并与Sokoban.cn及Matthias Selle公开复刻核对。未使用原作美术/音频。关卡再分发许可尚未确认，公开源码程序的许可不能代替第三方关卡许可；本轮源工程迭代没有发布或上传。

2026-11-29原创程序化模型：scripts/ui/voxel_asset_factory.gd为统一箱体、顶盖图标及弹簧/胶合/拆胶/磁体的源资产；BoardView3D负责接入。由本项目开发Agent按用户方向编写，无外部素材、生成图片或新增字体依赖。各类型/色系/状态及技术预算清单见art-direction.md，实际GPU样张入口tests/assets_visual_smoke.gd。栅格资源报告不适用于这些原生几何；验证见verification/top-icons-assets.md。


2026-11-27；状态：开发版占位资源，最终美术/字体/听感待审核。Windows、Mobile渲染器、正交45°斜俯视，一格一单位；界面1280×720、最低960×540。

| 资源 | 来源和用途 | 替换边界 |
| --- | --- | --- |
| icon.svg | 本项目以SVG代码制作，Codex辅助；128×128深蓝底、木箱与薄荷目标框 | 无第三方图形；项目整体分发许可由所有者确定 |
| board_view_3d.gd的模型/材质 | 项目程序化PrimitiveMesh，临时角色/箱/机关 | 形状/文字配合颜色；替换不改规则 |
| build_canvas.gd的符号 | 项目Canvas绘制，图形标签与重2/力2提示 | 编辑和3D共用配对语义 |
| 墙梯与攀登提示 | 项目程序化梯框/横档、顶面落脚框及提示文字，Codex辅助，无外部位图 | 梯面与普通墙形状区分；高度关当前仅新能力/演示使用，最终可读性仍需真人验证 |
| 操作位配色与图标 | 项目已有程序化图标复用；弹簧金、胶绿、磁体蓝、爆破橙、强化紫，并保留形状提示 | 未使用外部素材；只有当前站位显示动作文字及目标强调，颜色不作为唯一提示。此次非FPS/显存达标声明 |
| action_feedback.gd声音 | 项目合成PCM，无下载/采样；详见audio-source.md | 没有第三方音乐，听感/响度待验 |
| 字体 | Godot默认字体与系统回退，未复制系统字体进工程 | 发行前仍须选定并分发许可明确的中文字体 |

图标沿用深蓝/金黄/薄荷色，不使用文字或外部位图，保留SVG源文件与圆角外透明像素；Godot原生导入后检查128像素与小图标轮廓。占位清单见assets-manifest.json，不表示整套美术定稿。

原Godot默认图标已经替换，不再代表本项目品牌。官方[标识资料](https://godotengine.org/press/)仅作来源参考，新SVG未复制Godot标识。游戏不依赖外部Skill、开发截图、下载的导出模板或用户字体文件。

2026-11-29 Demo字体固定化：菜单/2D主题和棋盘Label3D统一使用assets/fonts/NotoSansCJKsc-Regular.otf，来源notofonts/noto-cjk固定提交f8d157532fbfaeda587e826d4cd5b21a49186f7c。未修改字体，完整许可与SHA256随assets/fonts/OFL.txt、source.json保存，发布包附FONT-OFL.txt。历史“字体仅系统回退”已被本段覆盖。
