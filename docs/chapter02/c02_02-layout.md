# c02_02 精确分层布局

状态：公共Loader/Session已验证；视觉与真人试玩待验证。更新：2026-11-26。

世界坐标[x,y,h]；x向右、y向下、h向上。默认镜头45°俯视/10°水平偏转；屏幕构图趋势为左上高、右下低，尚待截图审核。

图例：s固定stone，#固定wall，b可破坏支撑，A角色，1/2/3箱，r落石，g目标，J喷口，空格为空气。实体/目标覆盖地形显示；下方对象表精确保留叠合关系。h=-1完整铺地；h=3/4全为空气。

## h=-1

```text
   01234567890
00 sssssssssss
01 sssssssssss
02 sssssssssss
03 sssssssssss
04 sssssssssss
05 sssssssssss
06 sssssssssss
07 sssssssssss
08 sssssssssss
```

## h=0

```text
   01234567890
00 ###########
01 #sss #    #
02 #sss #    #
03 #    b    #
04 #   1b  g #
05 #  A #    #
06 #    # g  #
07 #    #    #
08 ###########
```

## h=1

```text
   01234567890
00 ###########
01 #    #    #
02 #  2 #    #
03 #    r    #
04 #         #
05 #    #    #
06 #    #    #
07 #    #    #
08 ###########
```

## h=2

```text
   01234567890
00 ###########
01 #    #    #
02 #    #    #
03 #         #
04 #         #
05 #    #    #
06 #    #    #
07 #    #    #
08 ###########
```

## 精确对象与固定体素约定

- 固定地板：所有x=0..10、y=0..8、h=-1，stone。
- 固定边界：x=0/10或y=0/8，h=0/1/2，wall。除下列覆盖/例外外无其他体素。
- 内部固定stone：[[1, 1, 0], [1, 2, 0], [2, 1, 0], [2, 2, 0], [3, 1, 0], [3, 2, 0]]
- 内部固定wall：[[5, 1, 0], [5, 1, 1], [5, 1, 2], [5, 2, 0], [5, 2, 1], [5, 2, 2], [5, 5, 0], [5, 5, 1], [5, 5, 2], [5, 6, 0], [5, 6, 1], [5, 6, 2], [5, 7, 0], [5, 7, 1], [5, 7, 2]]
- 可破坏支撑：[[5, 3, 0], [5, 4, 0]]

### actors

```json
[
  {
    "id": "actor_1",
    "map_id": "main",
    "position": [
      3,
      5,
      0
    ],
    "base_strength": 1,
    "abilities": []
  }
]
```

### boxes

```json
[
  {
    "id": "box_1",
    "map_id": "main",
    "position": [
      4,
      4,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  },
  {
    "id": "box_2",
    "map_id": "main",
    "position": [
      3,
      2,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  }
]
```

### goals

```json
[
  {
    "id": "goal_1",
    "map_id": "main",
    "position": [
      8,
      4,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "goal_2",
    "map_id": "main",
    "position": [
      7,
      6,
      0
    ],
    "accept_tag": "neutral"
  }
]
```

### rocks

```json
[
  {
    "id": "rock_1",
    "map_id": "main",
    "position": [
      5,
      3,
      1
    ]
  }
]
```

### hazards

```json
[]
```

### 初始资源

```json
{
  "actor_1": {
    "wall_bomb": 1,
    "power_charge": 0
  }
}
```

全部精确数据以对应data/levels JSON为运行来源。图只表示初态，落下后的动态位置由公共规则结算。

## revision2迁移（2026-11-28）

几何与初始对象不变。revision2追加contextual_climbing+explicit_controls，ladders=[]；公共move判定攀登，E不再选择攀箱。唯一detonator=(4,4,0)，目标=(5,4,0)；初态箱1覆盖站位，移箱后E预览/Enter确认。高货到(4,3,0)后经(3,3,0)→(3,2,1)→(4,2,0)换面，不添挡块。
