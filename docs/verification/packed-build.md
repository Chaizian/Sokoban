# 数据包与源码外运行验证

2026-11-27，Windows/Godot4.7.2.stable.official.ed1daf0bf，Mobile/D3D12、RTX3050Ti Laptop。状态：PCK资源闭环verified；独立Windows EXE仍needs validation，不等同产品发行。

export_presets.cfg由本机编辑器原生Windows平台create_preset默认值生成；显式包含data/levels/*.json和data/demos/*.json，排除docs/tests/tools。一次性编辑器API探针虽生成配置，但提前退出曾出现RID释放错误，日志保留，未将探针退出0算作干净运行；生成器留工程外，正式export-pack/运行日志另行检查。

最终命令：`tools/verify_packed_build.ps1 -Godot <4.7.2引擎> -Graphics -Minimum`。工具创建无缓存副本，import→export-pack→从空目录加载PCK；三个阶段退出0，无SCRIPT ERROR/ERROR。证据`.dev-checks/packed_fcebe235b33b47b2a96b91cdf62d9dca/`，QA日志16项0失败，数据包862416字节。先前14项批次为补重箱图形组合检查之前版本，不冒充同一覆盖范围。

QA覆盖：12关和主菜单资源、打包中不含开发文档/测试/工具、正式第四章元素变化与完整续玩历史、图形关卡JSON导入/保存草稿/可玩文件/导出/试玩/返回/成绩重读、重箱拒绝原子性/磁力搬运、重2金属箱与triangle目标组合创作和通关。真实GPU最低960×540；另早期无界面11/0、GPU12/0只覆盖当时版本。

测试器和命令输入报告在包外，仅提供QA操作；游戏的场景/规则/关卡/编辑器从PCK加载，不依赖源码或Skill。App重建用于PCK文件重读；三个独立进程的完整恢复另由verify_tagged_resume验证，不混称同一证据。PCK仍需要同版本Godot运行，未声称是独立EXE。

Windows精确模板当前缺失。已核实[官方4.7.2发行页](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)与模板/SHA512清单链接；GitHub API曾限流，资产下载多次遇到EOF/连接重置，未得到完整模板，未做校验/安装或擅自改版本。不得将后续export-release命令示例视为已执行成功。

图标已替换为项目原创SVG，Godot导入尺寸128×128、透明角与PNG生成退出0，主Agent检查实际预览；资源来源见assets-sources.md。最终字体/音画、真人首次理解、性能和独立EXE完整流程仍待验收。未提交/推送Git。
