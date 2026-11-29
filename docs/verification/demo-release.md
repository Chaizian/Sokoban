# Demo 0.1.0 发布收尾

更新：2026-11-29；状态：菜单/字体/独立发布验证通过，源码冻结/包校验结果由最终VERSION.json及本轮交接给出。换机和真人试玩按用户明确要求跳过，由用户安排，不能标通过。

1. 默认菜单只保留继续、开始、选关、编辑器、设置、退出。开发预览不构建，仅源码developer_tools=true显式开启；相关旧UI测试按此设置迁移。
2. 固定NotoSansCJKsc-Regular.otf，官方notofonts/noto-cjk提交f8d157532fbfaeda587e826d4cd5b21a49186f7c，原始字体及OFL/来源摘要均在assets/fonts；主题和棋盘Label3D共用。首次API取版本被限流，改用git ls-remote读取HEAD后按提交下载，不复制系统字体。
3. 玩家README重写，旧版入口文字归档docs/history；demo-play.md为随包说明，demo-playtest.md由用户执行，反馈项未测。
4. 菜单及字体GPU最低窗口55检查0失败，.dev-logs/demo-menu.log，截图demo-menu-960.png。普通/QA导出在独立副本windows_7107d52be8f1444a9f0e371d48ba84f5，所有阶段通过；qa.stdout记录正式菜单无开发入口、PCK中文字体、全部主线/编辑器/后台存档，664检查0失败。普通EXE及PCK必须一起分发。
5. 新增tools/package_demo.ps1，只拷贝正式EXE/PCK、引擎及字体许可、来源、试玩说明/反馈表、版本与校验摘要，排除QA程序；拒绝脏工作树和覆盖既有版本。

迁移中的旧chapter04_first_ui_smoke第一次未开启developer_tools，旧菜单断言失败并访问null；属于测试未迁移，修复为显式开启后重跑，保留原日志verify_84d80a1d31514b548af31dc94e4305c7。未为满足旧断言恢复玩家菜单的开发入口。

原有113入口验证属于上轮；本轮只改展示与字体，主线数据/core未动。Demo不是原完整产品全部验收：其他设备/真人理解/完整扩展/最终音画与长局性能边界仍见tasks.md和相关verification。冻结仅本地提交，不推送远端。

## 最终收尾证据

19个界面入口全部PASS（verify_fb88714ce6b04d33a30c17ffe38b040e），包括三关开发预览、正常章节流程、字体最低窗口、后台保存与Demo菜单。176脚本0损坏。源码本地冻结9e69f30db3251faf689d0b9fbcd1c19d96634fd8；只含源工程/资源/必要配置，无EXE/PCK/缓存/个人存档。git diff --cached --check通过，提交前未发现输出文件或敏感路径。

直接本地clone遇到源仓库所有者保护；未关闭全局安全检查，改用本地git bundle再clone。干净克隆demo_clean_e0e993a4e8214223ae9bc1cf093badfb无.godot缓存，导入exit0、176脚本0损坏、存档290/0。没有把前两次失败的clone当通过。

发布包在工作区releases/KuroSokoban-Demo-0.1.0.zip，VERSION.json固定上述源码提交。SHA256SUMS所有摘要与ZIP白名单校验通过；包含正式EXE/PCK、引擎/字体许可、字体来源、试玩说明/反馈表和版本摘要，不包含QA程序。解压目录的正式EXE从空目录启动exit0，demo-package-main.log无脚本/引擎错误。

换机/真人试玩由用户明确安排，本轮跳过；反馈表保留未测，未编造反馈或标记外机通过。源码冻结和发布包完成，本轮最后按5h5%警戒收尾，不为耗尽最后余额新增工作。未购买、重置或推送远端。
