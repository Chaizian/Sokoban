# 正交视角角度调整

历史记录：以下为图片审核前的60°轴齐尝试，已由用户最终确认的45°俯视/10°偏转替代并在V1.5应用。当前实现与验证见v1-5.md，勿再按下文旧角度开发。

日期：2026-11-25。依据用户澄清：保留正交投影，调整相机倾斜与水平方位，减少上下左右错位；不向玩家增加三方案选择。

当前默认：60°俯视、水平朝向对齐棋盘纵轴，正交投影。世界X轴在屏幕水平，地图纵向在屏幕竖直；仍可见方块侧面。四次90°旋转始终维持轴线对齐；V俯视、C复位到60°默认视角。

开发对照保留原斜视、60°轴齐、75°近俯视三个正交角度，仅由tests/camera_comparison.gd调用，游戏中没有新增下拉框或1/2/3切换。原斜视使用之前的Vector3(7,12,10)方向，并非严格标准等距相机。未改变体素数据、命令、成绩hash或存档格式。

实测：camera_comparison在GPU运行683项检查0失败，涵盖三种角度、四方位、俯视、三种视口尺寸、投影轴线及只读状态；app_smoke在实际Mobile/D3D12运行48项检查0失败，三关、旋转映射、撤销/保存恢复通过。该结果不代表已经做过真人方向感测试。

对比图：工作区.dev-logs/camera-comparison.png，单图camera-classic.png、camera-aligned.png、camera-near_top.png；正式游戏画面v1-app-01.png。最终日志camera-ortho-app.log与camera-ortho-comparison.log。

Camera3D正交投影及轴向取景依据[官方文档](https://docs.godotengine.org/en/stable/classes/class_camera3d.html)。原V1等距外观截图保留历史；当前以本记录及最新源码为准。
