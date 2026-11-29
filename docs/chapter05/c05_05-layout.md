# c05_05 精确体素及对象表

状态：由当前运行时JSON生成；坐标0起、x右、y下、h上，体素层与对象层分离。更新：2026-11-29。

尺寸18×12；min_h=-2，height=6。`S`石、`#`墙、`B`可破坏、`L`熔岩、`F`霜、`W`水、`I`冰、`.`空体素。空体素不等于可通行，须结合其下方支撑与对象。

## h=-2

```text
   012345678901234567
00|SSSSSSSSSSSSSSSSSS
01|SSSSSSSSSSSSSSSSSS
02|SSSSSSSSSSSSSSSSSS
03|SSSSSSSSSSSSSSSSSS
04|SSSSSSSSSSSSSSSSSS
05|SSSSSSSSSSSSSSSSSS
06|SSSSSSSSSSSSSSSSSS
07|SSSSSSSSSSSSSSSSSS
08|SSSSSSSSSSSSSSSSSS
09|SSSSSSSSSSSSSSSSSS
10|SSSSSSSSSSSSSSSSSS
11|SSSSSSSSSSSSSSSSSS
```

## h=-1

```text
   012345678901234567
00|SSSSSSSSSSSSSSSSSS
01|SSSSSSSSSSSSSSSSSS
02|SSSS.SSSSSSSSSSSSS
03|SSSS.SSSSSSSSSSSSS
04|SSSS.SSSSSSSSSSSSS
05|SSSSSSSSS....SSSSS
06|SSSSSSSSSSL.WSSSSS
07|SSSSSSSSS....SSSSS
08|SSSSSSSSS....SSSSS
09|SSSSSSSSS....SSSSS
10|SSSSSSSSSSSSSSSSSS
11|SSSSSSSSSSSSSSSSSS
```

## h=0

```text
   012345678901234567
00|##################
01|#SSSSSSSS........#
02|#SSSSSS..........#
03|#SSSSSS..........#
04|#SSS.SS..........#
05|#SSSSSS..B.......#
06|#.S......B.F....S#
07|#................#
08|#................#
09|#................#
10|#................#
11|##################
```

## h=1

```text
   012345678901234567
00|##################
01|#................#
02|#................#
03|##...............#
04|##.....#.........#
05|#...S............#
06|#................#
07|#................#
08|#................#
09|#................#
10|#................#
11|##################
```

## h=2

```text
   012345678901234567
00|##################
01|#................#
02|#................#
03|#................#
04|#................#
05|#................#
06|#................#
07|#................#
08|#................#
09|#................#
10|#................#
11|##################
```

## h=3

```text
   012345678901234567
00|##################
01|#................#
02|#................#
03|#................#
04|#................#
05|#................#
06|#................#
07|#................#
08|#................#
09|#................#
10|#................#
11|##################
```

## actors

```json
[
  {
    "abilities": [],
    "base_strength": 1.0,
    "id": "actor_1",
    "map_id": "main",
    "position": [
      2,
      6,
      1
    ]
  }
]
```

## boxes

```json
[
  {
    "id": "box_1",
    "map_id": "main",
    "position": [
      2,
      3,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "material": "metal"
  },
  {
    "id": "box_2",
    "map_id": "main",
    "position": [
      2,
      5,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  },
  {
    "id": "water",
    "map_id": "main",
    "position": [
      10,
      8,
      -1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "element": "water"
  },
  {
    "id": "fire",
    "map_id": "main",
    "position": [
      11,
      7,
      -1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "element": "fire"
  },
  {
    "id": "ice",
    "map_id": "main",
    "position": [
      12,
      8,
      -1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "element": "ice"
  }
]
```

## goals

```json
[
  {
    "id": "metal_goal",
    "map_id": "main",
    "position": [
      15,
      6,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "tool_goal",
    "map_id": "main",
    "position": [
      14,
      8,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "water_goal",
    "map_id": "main",
    "position": [
      11,
      7,
      -1
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "fire_goal",
    "map_id": "main",
    "position": [
      11,
      8,
      -1
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "ice_goal",
    "map_id": "main",
    "position": [
      12,
      7,
      -1
    ],
    "accept_tag": "neutral"
  }
]
```

## features

```json
[
  {
    "id": "spring_1",
    "kind": "spring",
    "map_id": "main",
    "position": [
      1,
      4,
      1
    ],
    "direction": "R",
    "range": 4,
    "capacity": 2
  },
  {
    "id": "glue_1",
    "kind": "glue",
    "map_id": "main",
    "position": [
      1,
      3,
      1
    ],
    "direction": "R",
    "mode": "bond"
  },
  {
    "id": "glue_2",
    "kind": "glue",
    "map_id": "main",
    "position": [
      7,
      4,
      1
    ],
    "direction": "L",
    "mode": "split"
  },
  {
    "id": "ice_lane",
    "kind": "ice",
    "map_id": "main",
    "position": [
      14,
      6,
      0
    ]
  },
  {
    "id": "portal_a",
    "kind": "portal",
    "map_id": "main",
    "position": [
      13,
      7,
      0
    ],
    "pair_id": "last"
  },
  {
    "id": "portal_b",
    "kind": "portal",
    "map_id": "main",
    "position": [
      14,
      8,
      0
    ],
    "pair_id": "last"
  },
  {
    "id": "magnet",
    "kind": "magnet",
    "map_id": "main",
    "position": [
      16,
      6,
      0
    ],
    "direction": "L",
    "range": 8,
    "mode": "attract"
  }
]
```

## rocks

```json
[
  {
    "id": "rock",
    "map_id": "main",
    "position": [
      9,
      5,
      1
    ]
  }
]
```

## hazards

```json
[
  {
    "id": "jet",
    "map_id": "main",
    "position": [
      17,
      8,
      0
    ],
    "direction": "L",
    "range": 4
  }
]
```

## stations

```json
[
  {
    "id": "detonator",
    "map_id": "main",
    "position": [
      8,
      6,
      0
    ],
    "action": "wall_bomb",
    "target_position": [
      9,
      6,
      0
    ]
  }
]
```
