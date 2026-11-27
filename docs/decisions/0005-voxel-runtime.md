# 0005：实施体素空间重构与第一章3D演示

日期：2026-11-25。依据：用户明确要求“重构并实现3d体素化地图/场景，并以第一章三个关卡作为演示用例”。

执行V0/V1：唯一运行模型schema3/sokoban/rules_version2；原schema2先严格验证再适配，不保留双规则运行时。位置Vector3i(x,y,h)，固定地板h=-1、第一章实体h=0；VoxelWorld提供体素/覆盖/占位/支撑查询，视图只读。

GamePage保留Control，通过SubViewportContainer显示GridMap/动态Mesh/正交Camera3D；相机与墙体剖切不改变规则。保留会话、前态历史、菜单与可靠文件写入组织，升级状态hash及恢复版本，旧Resume2保留后再覆盖。

本切片第一章保持传统动作，不实现攀上、重力、胶或元素；这些仍是后续正式范围。数据和验收以data-schema及verification/voxel-v1为准；没有独立导出或完整产品完成声明。
